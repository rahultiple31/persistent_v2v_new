variable "japac_lex_child_directed" {
  type     = bool
  nullable = false
  default  = true
}

# Layer 6: Lex bots. Alias resource policies use the PROD instance ARN, and
# each bot is added to the instance's Lex list (both were problems in dev).

locals {
  # The survey and queue bots use en_US for Singapore English.
  japac_lex_locale_map = {
    en_US = "en_US"
    en_SG = "en_US"
    ja_JP = "ja_JP"
    zh_CN = "zh_CN"
  }
  japac_lex_locale_ids = toset(values(local.japac_lex_locale_map))

  # IT Support uses its own native locales with Amazon Connect agentic voice.
  it_support_lex_locale_ids = toset(["en_US", "en_SG", "ja_JP", "zh_CN"])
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
  locale_ids        = local.japac_lex_locale_ids
  child_directed    = var.japac_lex_child_directed
  python_executable = var.python_executable

  japac_bot_type = "yesNo"

  alias_text_logs_enabled = !var.japac_lex_child_directed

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
  locale_ids        = local.japac_lex_locale_ids
  child_directed    = var.japac_lex_child_directed
  python_executable = var.python_executable

  japac_bot_type = "customerQueueFlowBot"

  alias_text_logs_enabled = !var.japac_lex_child_directed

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

# Verify the built-in intent in this region before replacing any DRAFT locales.
data "external" "it_support_lex_locales" {
  program = [
    var.python_executable,
    abspath("${path.module}/../../modules-dev-japac/lex_bot/configure_it_support.py"),
    "--check-locales",
  ]

  query = {
    region  = var.aws_region
    locales = jsonencode(sort(tolist(local.it_support_lex_locale_ids)))
  }
}

# IT Support uses AmazonQinConnect and the built-in FallbackIntent in every locale.
module "lex_bot" {
  source = "../../modules-dev-japac/lex_bot"

  depends_on = [data.external.it_support_lex_locales]

  providers = {
    aws   = aws.us_east_1
    awscc = awscc.us_east_1
  }

  bot_name          = var.it_support_bot.name
  child_directed    = true
  locale_ids        = local.it_support_lex_locale_ids
  python_executable = var.python_executable

  it_support_configuration = {
    assistant_arn        = data.external.ai_assistant.result.assistant_arn
    connect_instance_arn = local.prod_instance_arn
    alias_name           = var.it_support_bot.alias_name
    # Text conversation logs of btsgsd-alias-prod-sso (log group from L02a).
    text_log_group_arn = data.aws_cloudwatch_log_group.lex_it_support.arn
    # Apply the same agentic voice settings to all four locales.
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
