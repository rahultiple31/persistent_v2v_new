output "bot_id" {
  value = aws_lexv2models_bot.this.id
}

output "execution_role_name" {
  value = aws_iam_role.lex.name
}

output "bot_alias_id" {
  value = try(awscc_lex_bot_alias.this[0].bot_alias_id, null)
}

output "bot_alias_arn" {
  value = try(awscc_lex_bot_alias.this[0].arn, null)
}

output "alias_bot_version" {
  value = try(aws_lexv2models_bot_version.alias_text_logs[0].bot_version, null)
}

output "bot_name" {
  value = aws_lexv2models_bot.this.name
}

output "locale_ids" {
  value = keys(aws_lexv2models_bot_locale.this)
}

output "published_bot_version" {
  description = "AWS-assigned published Lex bot version (JAPAC bots: the alias version)."
  value = var.japac_bot_type != null ? (
    try(aws_lexv2models_bot_version.alias_text_logs[0].bot_version, null)
  ) : try(aws_lexv2models_bot_version.yesno_version_1[0].bot_version, null)
}

output "japac_bot_configuration" {
  description = "JAPAC Lex bot alias, version, locales, intent utterance counts and conversation logs (null when japac_bot_type is null)."
  value = var.japac_bot_type == null ? null : {
    bot_name   = var.bot_name
    bot_id     = aws_lexv2models_bot.this.id
    alias_name = var.alias_configuration.name
    alias_id   = awscc_lex_bot_alias.this[0].bot_alias_id
    alias_arn  = awscc_lex_bot_alias.this[0].arn
    version    = aws_lexv2models_bot_version.alias_text_logs[0].bot_version
    locales    = sort(tolist(var.locale_ids))

    sample_utterances = local.japac_selected_intents

    intents = {
      for locale, intents in local.japac_selected_intents :
      locale => merge(
        { for intent, utterances in intents : intent => length(utterances) },
        { FallbackIntent = 0 }
      )
    }

    total_utterances = sum([
      for locale, intents in local.japac_selected_intents :
      sum([for intent, utterances in intents : length(utterances)])
    ])

    conversation_logs = {
      text_enabled  = local.alias_text_logs
      audio_enabled = false
      log_group_arn = local.alias_text_logs ? var.alias_configuration.text_log_group_arn : null
      log_prefix    = local.alias_text_logs ? var.alias_configuration.name : null
    }
  }
}

output "connect_bot_alias_arn" {
  value      = try(awscc_lex_bot_alias.this[0].arn, null)
  depends_on = [awscc_connect_integration_association.lex_alias]
}
