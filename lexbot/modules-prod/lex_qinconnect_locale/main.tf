resource "terraform_data" "locale" {
  triggers_replace = {
    bot_id              = var.bot_id
    bot_name            = var.bot_name
    locale_id           = var.locale_id
    alias_id            = var.alias_id
    assistant_arn       = var.assistant_arn
    delete_intents      = jsonencode(var.delete_intents)
    script_hash         = filesha256("${path.module}/configure_lex_qinconnect_locale.py")
    version_script_hash = filesha256("${path.module}/../lex_bot_version/publish_version.py")
  }

  provisioner "local-exec" {
    interpreter = ["python"]
    command     = abspath("${path.module}/configure_lex_qinconnect_locale.py")

    environment = {
      LEX_BOT_ID         = self.triggers_replace.bot_id
      LEX_BOT_NAME       = self.triggers_replace.bot_name
      LEX_LOCALE_ID      = self.triggers_replace.locale_id
      LEX_ASSISTANT_ARN  = self.triggers_replace.assistant_arn
      LEX_AWS_REGION     = split(":", self.triggers_replace.assistant_arn)[3]
      LEX_DELETE_INTENTS = self.triggers_replace.delete_intents
    }
  }

  provisioner "local-exec" {
    interpreter = ["python"]
    command     = abspath("${path.module}/../lex_bot_version/publish_version.py")

    environment = {
      LEX_CONFIGURATION = jsonencode({
        account_id = split(":", self.triggers_replace.assistant_arn)[4]
        region     = split(":", self.triggers_replace.assistant_arn)[3]
        bot_id     = self.triggers_replace.bot_id
        bot_name   = self.triggers_replace.bot_name
        locale_id  = self.triggers_replace.locale_id
        alias_id   = self.triggers_replace.alias_id
      })
    }
  }
}
