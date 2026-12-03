module "lex_bot" {
  count  = 1
  source = "../../modules-prod/lex_bot"

  providers = {
    aws   = aws.ap_southeast_1
    awscc = awscc.ap_southeast_1
  }

  bot_name       = local.it_support_bot.name
  child_directed = true
  locale_ids     = ["en_US", "es_419", "fr_CA"]

  # The V2V assistant (whose SupportAgent the Main IB flow passes to this bot)
  # and the V2V instance allowed to call the alias.
  it_support_configuration = {
    assistant_arn        = local.v2v_assistant_arn
    connect_instance_arn = local.prod_ap_connect_instance_arn
    alias_name           = local.it_support_bot.alias_name
  }
}

module "lex_yesno_bot" {
  count  = 1
  source = "../../modules-prod/lex_bot"

  providers = {
    aws   = aws.ap_southeast_1
    awscc = awscc.ap_southeast_1
  }

  bot_name       = "BTSGSD-PROD-US-yesNo"
  locale_ids     = ["en_US", "es_419", "fr_CA"]
  child_directed = true

  enable_english_yesno_intents = true
  enable_spanish_yesno_intents = true

  publish_yesno_version = true

  alias_configuration = {
    name                 = "BTSGSD-PROD-US-PROD"
    lambda_function_arn  = module.lex_yesno[0].lambda_arn
    connect_instance_arn = local.prod_ap_connect_instance_arn
    text_log_group_arn   = module.v2v_foundation.lex_log_group_arns["${local.v2v_name_prefix}-yesNo"]
  }
}

module "lex_customer_queue_flow_bot" {
  count  = 1
  source = "../../modules-prod/lex_bot"

  providers = {
    aws   = aws.ap_southeast_1
    awscc = awscc.ap_southeast_1
  }

  bot_name       = "BTSGSD-PROD-US-customerQueueFlowBot"
  locale_ids     = ["en_US", "es_419", "fr_CA"]
  child_directed = true

  enable_english_customer_queue_intents = true
  enable_spanish_customer_queue_intents = true

  # Build all supported APAC locales, then publish the version used by the alias.
  # AWS assigns Version 1 only on this bot's first-ever publication.
  publish_customer_queue_version = true

  alias_configuration = {
    name                 = "BTSGSD-PROD-US-PROD"
    lambda_function_arn  = module.lex_queueflow_callback[0].lambda_arn
    connect_instance_arn = local.prod_ap_connect_instance_arn
    text_log_group_arn   = module.v2v_foundation.lex_log_group_arns["${local.v2v_name_prefix}-customerQueueFlowBot"]
  }
}
