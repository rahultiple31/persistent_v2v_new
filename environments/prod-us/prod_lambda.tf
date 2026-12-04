module "BTSGSD-PROD-US-SNOW" {
  code_signing_config_arn = local.prod_code_signing_arn

  count  = 1
  source = "../../modules-prod/lambda-snow-btsgsd-prod"

  providers = {
    aws      = aws.us_east_1
    external = external
  }

  function_name         = "BTSGSD-PROD-US-SNOW"
  connect_instance_arn  = local.prod_us_connect_instance_arn
  ai_agent_source_arn   = local.prod_agent_source_arn
  environment_variables = merge(var.prod_runtime_settings.snow_environment, { SN_INSTANCE = var.prod_us_prod.servicenow_instance, SN_SECRET_NAME = var.prod_us_prod.servicenow_secret_name })
  python_executable     = var.prod_runtime_settings.python_executable
  reserved_concurrency  = var.prod_runtime_settings.snow_reserved_concurrency
  common_tags           = local.prod_tags
  otel_layer_arn        = var.prod_us_prod.otel_layer_arn
  execution_role_name   = var.prod_us_prod.lambda_role_names.snow

  lambda_vpc = {
    subnet_ids         = var.prod_us_prod.subnet_ids
    security_group_ids = [local.lambda_core_group_id, aws_security_group.lambda_internet.id]
  }

  depends_on = [
    aws_iam_role_policy_attachment.snow_lambda_vpc_access_policy,
    aws_vpc_security_group_egress_rule.lambda_core_endpoints,
    aws_vpc_security_group_egress_rule.lambda_core_gateway,
    aws_vpc_security_group_egress_rule.lambda_internet_https,
  ]
}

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

module "BTSGSD-PROD-US-UpdateSessionAttributes" {
  code_signing_config_arn = local.prod_code_signing_arn

  count  = 1
  source = "../../modules-prod/UpdateSessionAttributes-prod"

  providers = {
    aws     = aws.us_east_1
    archive = archive
  }

  function_name              = "BTSGSD-PROD-US-UpdateSessionAttributes"
  source_file                = "${path.module}/metadata/session-attributes/lambda_function.py"
  zip_path                   = "${path.module}/metadata/session-attributes/lambda_function.zip"
  connect_instance_arn       = local.prod_us_connect_instance_arn
  assistant_id               = local.prod_assistant_id
  common_tags                = local.prod_tags
  lambda_vpc                 = local.prod_lambda_vpc
  otel_layer_arn             = var.prod_us_prod.otel_layer_arn
  warmup_scheduler_role_name = var.prod_us_prod.lambda_role_names.warmup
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

module "views_lambda" {
  code_signing_config_arn = local.prod_code_signing_arn

  count  = 1
  source = "../../modules-prod/views_lambda"

  providers = {
    aws = aws.us_east_1
  }

  function_name              = "${local.prod_name_prefix}-views"
  connect_instance_arn       = local.prod_us_connect_instance_arn
  vpc_id                     = var.prod_us_prod_network.vpc_id
  subnet_ids                 = var.prod_us_prod.subnet_ids
  security_group_ids         = var.prod_us_prod.additional_security_group_ids
  core_security_group_name   = data.aws_security_group.prod_lambda_core.name
  common_tags                = local.prod_tags
  otel_layer_arn             = var.prod_us_prod.otel_layer_arn
  warmup_scheduler_role_name = var.prod_us_prod.lambda_role_names.warmup
}

module "conversion_of_queue_metrics" {
  code_signing_config_arn = local.prod_code_signing_arn

  count  = 1
  source = "../../modules-prod/conversionOfQueueMetrics-prod"

  providers = {
    aws = aws.us_east_1
  }

  function_name        = "BTSGSD-PROD-US-conversionOfQueueMetrics"
  iam_role_name        = var.prod_us_prod.lambda_role_names.queue_metrics
  log_group_name       = "/aws/lambda/BTSGSD-PROD-US-conversionOfQueueMetrics"
  zip_path             = data.archive_file.prod_lambda["queue-metrics"].output_path
  queue_info_table_arn = module.prod_foundation.resources.queue_metrics_table_arn

  environment_variables = {
    TableName   = module.prod_foundation.resources.queue_metrics_table_name
    LOG_LEVEL   = "DEBUG"
    TTL_SECONDS = "86400"
  }

  common_tags    = local.prod_tags
  lambda_vpc     = local.prod_lambda_vpc
  otel_layer_arn = var.prod_us_prod.otel_layer_arn
  package_hash   = data.archive_file.prod_lambda["queue-metrics"].output_base64sha256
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
