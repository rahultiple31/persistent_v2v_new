# Layer 6: Lex bots. Alias resource policies use the PROD instance ARN, and
# each bot is added to the instance's Lex list (both were problems in dev).

# EMEA languages of the yesNo and customerQueueFlowBot bots. Every locale is
# configured by configure_french_locale.py (modules-dev-japac/lex_bot/fr_ca.tf)
# with the utterances in modules-dev-japac/lex_bot/emea_intents.tf.
locals {
  emea_lex_locale_ids = [
    "en_GB", # English (United Kingdom)
    "es_ES", # Spanish (Spain)
    "pt_PT", # Portuguese (Portugal)
    "nl_NL", # Dutch (Netherlands)
    "de_DE", # German (Germany)
    "fr_FR", # French (France)
    "it_IT", # Italian (Italy)
  ]
}

# yesNo: skipped when D10 says it already exists in prod.
# Intents per locale: repeat, yes, no, dtmf and the built-in FallbackIntent.
module "lex_yesno_bot" {
  count  = var.d10_done_rows_already_in_prod ? 0 : 1
  source = "../../modules-dev-japac/lex_bot"

  providers = {
    aws   = aws.us_east_1
    awscc = awscc.us_east_1
  }

  bot_name          = local.names.yesno_bot
  locale_ids        = local.emea_lex_locale_ids
  child_directed    = true
  python_executable = var.python_executable

  emea_bot_type = "yesNo"

  # Text conversation logs to /aws/lex/BTSGSD-DEV-JAPAC-yesNo, as set on the
  # alias in the console (2026-12-10), although the bot is child-directed.
  alias_text_logs_enabled = true

  alias_configuration = {
    name                 = var.lex_alias_name
    lambda_function_arn  = data.aws_lambda_function.lex_yesno.arn
    connect_instance_arn = local.prod_instance_arn
    text_log_group_arn   = data.aws_cloudwatch_log_group.lex["yesno"].arn
  }
}

# customerQueueFlowBot: skipped when D10 says it already exists in prod.
# Intents per locale: repeat, virtualQueue, voicemail and the built-in FallbackIntent.
module "lex_customer_queue_flow_bot" {
  count  = var.d10_done_rows_already_in_prod ? 0 : 1
  source = "../../modules-dev-japac/lex_bot"

  providers = {
    aws   = aws.us_east_1
    awscc = awscc.us_east_1
  }

  bot_name          = local.names.customer_queue_bot
  locale_ids        = local.emea_lex_locale_ids
  child_directed    = true
  python_executable = var.python_executable

  emea_bot_type = "customerQueueFlowBot"

  # Text conversation logs to /aws/lex/BTSGSD-DEV-JAPAC-customerQueueFlowBot, as
  # set on the alias in the console (2026-12-10), although the bot is child-directed.
  alias_text_logs_enabled = true

  alias_configuration = {
    name                 = var.lex_alias_name
    lambda_function_arn  = data.aws_lambda_function.lex_queue_callback.arn
    connect_instance_arn = local.prod_instance_arn
    text_log_group_arn   = data.aws_cloudwatch_log_group.lex["customer_queue"].arn
  }
}

data "aws_cloudwatch_log_group" "lex" {
  for_each = var.d10_done_rows_already_in_prod ? {} : {
    yesno          = local.names.yesno_log_group
    customer_queue = local.names.customer_queue_log
  }
  provider = aws.us_east_1
  name     = each.value
}

# IT Support bot (multilingual, Q in Connect). Its alias is created by
# configure_it_support.py with a resource policy for the prod instance.
# Same seven EMEA languages as the other two bots. Intents per locale, as in
# English: AmazonQinConnect (Q in Connect) and the built-in FallbackIntent.
module "lex_bot" {
  source = "../../modules-dev-japac/lex_bot"

  providers = {
    aws   = aws.us_east_1
    awscc = awscc.us_east_1
  }

  bot_name          = var.it_support_bot.name
  child_directed    = true
  locale_ids        = local.emea_lex_locale_ids
  python_executable = var.python_executable

  it_support_configuration = {
    assistant_arn        = data.external.ai_assistant.result.assistant_arn
    connect_instance_arn = local.prod_instance_arn
    alias_name           = var.it_support_bot.alias_name
    # Text conversation logs of btsgsd-alias-prod-sso (log group from L02a).
    text_log_group_arn = data.aws_cloudwatch_log_group.lex_it_support.arn
    # All 7 locales, as set in the console on 2026-12-14: Speech model "Amazon
    # Connect agentic voice", End of turn threshold 0.7, Timeout 1500 ms.
    # configure_it_support.py also sets high noise tolerance and speaker
    # diarization on every locale of this bot.
    speech_recognition = {
      speech_model_preference          = "Advanced"
      end_of_turn_confidence_threshold = 0.7
      silence_timeout_ms               = 1500
    }
  }
}

data "aws_cloudwatch_log_group" "lex_it_support" {
  provider = aws.us_east_1
  name     = local.names.it_support_log_group
}

# 6b. Adds the IT Support alias to the instance's Lex list (the script above
# does not). Runs after lex_bot because the alias is found by name.
module "lex_it_support_connect" {
  source = "../../modules-dev-japac/connect_lex_bot_association"

  providers = {
    awscc = awscc.us_east_1
  }

  instance_arn      = local.prod_instance_arn
  bot_name          = var.it_support_bot.name
  alias_name        = var.it_support_bot.alias_name
  python_executable = var.python_executable
}
