module "BTSGSD-PROD-US-ServiceNow_Interaction" {
  code_signing_config_arn = local.prod_code_signing_arn

  count  = 1
  source = "../../modules-prod/lambda-servicenow-interaction"

  providers = {
    aws      = aws.us_east_1
    external = external
  }

  common_tags           = local.prod_tags
  connect_instance_arn  = local.prod_us_connect_instance_arn
  ai_agent_source_arn   = local.prod_agent_source_arn
  environment_variables = merge(var.prod_runtime_settings.servicenow_interaction_environment, { SN_INSTANCE = var.prod_us_prod.servicenow_instance })
  python_executable     = var.prod_runtime_settings.python_executable
  reserved_concurrency  = var.prod_runtime_settings.servicenow_interaction_reserved_concurrency
  lambda_vpc            = local.prod_lambda_vpc
  otel_layer_arn        = var.prod_us_prod.otel_layer_arn
}

module "BTSGSD-PROD-US-Nextthink_Handoff" {
  code_signing_config_arn = local.prod_code_signing_arn

  count  = 1
  source = "../../modules-prod/lambda-nextthink-handoff"

  providers = {
    aws      = aws.us_east_1
    external = external
  }

  common_tags           = local.prod_tags
  python_executable     = var.prod_runtime_settings.python_executable
  environment_variables = var.prod_runtime_settings.nexthink_environment
  reserved_concurrency  = var.prod_runtime_settings.nexthink_reserved_concurrency
  secret_kms_key_arn    = var.prod_runtime_settings.nexthink_secret_kms_key_arn
  otel_layer_arn        = var.prod_us_prod.otel_layer_arn
  secret_name           = var.prod_us_prod.nexthink_secret_name
  execution_role_name   = var.prod_us_prod.lambda_role_names.nexthink
}

module "silence_guard-prod" {
  code_signing_config_arn = local.prod_code_signing_arn

  count  = 1
  source = "../../modules-prod/silence_guard-prod"

  providers = {
    aws = aws.us_east_1
  }

  connect_instance_arn       = local.prod_us_connect_instance_arn
  common_tags                = local.prod_tags
  lambda_vpc                 = local.prod_lambda_vpc
  otel_layer_arn             = var.prod_us_prod.otel_layer_arn
  warmup_scheduler_role_name = var.prod_us_prod.lambda_role_names.warmup
}

module "lex_queueflow_callback" {
  code_signing_config_arn = local.prod_code_signing_arn

  count  = 1
  source = "../../modules-prod/BTSGSD-lex-QueueFlow-Callback-prod"

  providers = {
    aws = aws.us_east_1
  }

  function_name  = "BTSGSD-PROD-US-lex-QueueFlow-Callback"
  iam_role_name  = var.prod_us_prod.lambda_role_names.queue_callback
  log_group_name = "/aws/lambda/BTSGSD-PROD-US-lex-QueueFlow-Callback"

  zip_path = data.archive_file.prod_lambda["queue-callback"].output_path

  layer_arn = var.prod_us_prod.otel_layer_arn

  environment_variables = {
    LOWER_THRESHOLD         = "0.4"
    UPPER_THRESHOLD         = "0.7"
    LOG_LEVEL               = "DEBUG"
    AWS_LAMBDA_EXEC_WRAPPER = "/opt/otel-instrument"
  }

  lex_bot_alias_arn = null
  common_tags       = local.prod_tags
  lambda_vpc        = local.prod_lambda_vpc
  otel_layer_arn    = var.prod_us_prod.otel_layer_arn
  package_hash      = data.archive_file.prod_lambda["queue-callback"].output_base64sha256
}

module "lex_yesno" {
  code_signing_config_arn = local.prod_code_signing_arn

  count  = 1
  source = "../../modules-prod/BTSGSD-lex-yesNo-prod"

  providers = {
    aws = aws.us_east_1
  }

  function_name  = "BTSGSD-PROD-US-lex-yesNo"
  iam_role_name  = var.prod_us_prod.lambda_role_names.yesno
  log_group_name = "/aws/lambda/BTSGSD-PROD-US-lex-yesNo"

  zip_path = data.archive_file.prod_lambda["yesno"].output_path

  layer_arn = var.prod_us_prod.otel_layer_arn

  environment_variables = {
    LOWER_THRESHOLD         = "0.4"
    UPPER_THRESHOLD         = "0.7"
    LOG_LEVEL               = "DEBUG"
    AWS_LAMBDA_EXEC_WRAPPER = "/opt/otel-instrument"
  }

  lex_bot_alias_arn = null
  common_tags       = local.prod_tags
  lambda_vpc        = local.prod_lambda_vpc
  otel_layer_arn    = var.prod_us_prod.otel_layer_arn
  package_hash      = data.archive_file.prod_lambda["yesno"].output_base64sha256
}
