module "lex_bot" {
  count  = 1
  source = "../../modules-prod/lex_bot"

  providers = {
    aws   = aws.us_east_1
    awscc = awscc.us_east_1
  }

  bot_name          = local.it_support_bot.name
  child_directed    = true
  locale_ids        = ["en_US", "fr_CA", "pt_BR", "es_419"]
  python_executable = var.prod_runtime_settings.python_executable

  # The V2V assistant (whose SupportAgent the Main IB flow passes to this bot)
  # and the V2V instance allowed to call the alias.
  it_support_configuration = {
    assistant_arn        = local.prod_assistant_arn
    connect_instance_arn = local.prod_us_connect_instance_arn
    alias_name           = local.it_support_bot.alias_name
  }
}

# Release the managed DRAFT locale from state without deleting it before the
# replacement version and alias are available.
moved {
  from = module.lex_bot[0].aws_lexv2models_bot_locale.this["hi_IN"]
  to   = aws_lexv2models_bot_locale.retired_it_support_hi_in
}

removed {
  from = aws_lexv2models_bot_locale.retired_it_support_hi_in

  lifecycle {
    destroy = false
  }
}

resource "terraform_data" "lex_it_support_hi_in_cleanup" {
  triggers_replace = {
    configuration = jsonencode({
      account_id = var.prod_us_account_id
      region     = var.aws_region
      bot_id     = module.lex_bot[0].bot_id
      bot_name   = local.it_support_bot.name
      locale_id  = "hi_IN"
    })
    script_hash = filesha256("${path.module}/../../modules-prod/lex_bot/delete_draft_locale.py")
    cli_hash    = filesha256("${path.module}/../../modules-prod/lex_bot/lex_cli.py")
  }

  provisioner "local-exec" {
    interpreter = [var.prod_runtime_settings.python_executable]
    command     = abspath("${path.module}/../../modules-prod/lex_bot/delete_draft_locale.py")

    environment = {
      LEX_CONFIGURATION = self.triggers_replace.configuration
    }
  }

  depends_on = [module.lex_bot]
}

module "lex_yesno_bot" {
  count  = 1
  source = "../../modules-prod/lex_bot"

  providers = {
    aws   = aws.us_east_1
    awscc = awscc.us_east_1
  }

  bot_name          = "BTSGSD-PROD-US-yesNo"
  locale_ids        = ["en_US", "es_419", "pt_BR", "fr_CA"]
  child_directed    = true
  python_executable = var.prod_runtime_settings.python_executable

  enable_english_yesno_intents    = true
  enable_spanish_yesno_intents    = true
  enable_portuguese_yesno_intents = true

  publish_yesno_version = true

  alias_configuration = {
    name                 = "BTSGSD-PROD-US-PROD"
    lambda_function_arn  = module.lex_yesno[0].lambda_arn
    connect_instance_arn = local.prod_us_connect_instance_arn
    text_log_group_arn   = module.prod_foundation.lex_log_group_arns["${local.prod_name_prefix}-yesNo"]
  }
}

module "lex_customer_queue_flow_bot" {
  count  = 1
  source = "../../modules-prod/lex_bot"

  providers = {
    aws   = aws.us_east_1
    awscc = awscc.us_east_1
  }

  bot_name          = "BTSGSD-PROD-US-customerQueueFlowBot"
  locale_ids        = ["en_US", "es_419", "pt_BR", "fr_CA"]
  child_directed    = true
  python_executable = var.prod_runtime_settings.python_executable

  enable_english_customer_queue_intents    = true
  enable_spanish_customer_queue_intents    = true
  enable_portuguese_customer_queue_intents = true

  # Build all configured locales, then publish the version used by the alias.
  # AWS assigns Version 1 only on this bot's first-ever publication.
  publish_customer_queue_version = true

  alias_configuration = {
    name                 = "BTSGSD-PROD-US-PROD"
    lambda_function_arn  = module.lex_queueflow_callback[0].lambda_arn
    connect_instance_arn = local.prod_us_connect_instance_arn
    text_log_group_arn   = module.prod_foundation.lex_log_group_arns["${local.prod_name_prefix}-customerQueueFlowBot"]
  }
}
