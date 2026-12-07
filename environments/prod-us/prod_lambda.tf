# Generated function ZIPs go under metadata/lambda. Keep them available at
# the same relative paths when applying a saved plan.
# Supply the existing production VMX3 dependency layer through
# prod_lambda.voicemail.layer_zip_path.

locals {
  prod_lambda_prefix = "BTSGSD-PROD-US"

  prod_lambda_connect_alias = lower(replace(
    "${var.contact_center_alias}-${var.environment}-${var.aws_region}",
    "_",
    "-"
  ))

  prod_lambda_connect_arn = module.connect_us_east_1[0].instance_arn

  prod_lambda_vpc = {
    subnet_ids = sort(tolist(var.prod_us_lambda_subnet_ids))

    security_group_ids = distinct(concat(
      [module.lambda_security_groups.core_security_group_id],
      var.prod_lambda.additional_security_group_ids
    ))
  }

  prod_lambda_package_names = {
    yesno            = "${local.prod_lambda_prefix}-lex-yesNo"
    "queue-callback" = "${local.prod_lambda_prefix}-lex-QueueFlow-Callback"
    "queue-metrics"  = "${local.prod_lambda_prefix}-conversionOfQueueMetrics"
  }

  prod_lex_environment = {
    LOWER_THRESHOLD = "0.4"
    UPPER_THRESHOLD = "0.7"
    LOG_LEVEL       = "DEBUG"
  }
}

data "archive_file" "prod_lambda" {
  for_each = local.prod_lambda_package_names

  type        = "zip"
  source_file = "${path.module}/metadata/${each.key}/lambda_function.py"
  output_path = "${path.module}/metadata/lambda/${each.value}.zip"
}

module "BTSGSD-PROD-US-SNOW" {
  count  = 1
  source = "../../modules-prod/lambda-snow-btsgsd-prod"

  providers = {
    aws      = aws.us_east_1
    archive  = archive
    external = external
  }

  function_name           = "${local.prod_lambda_prefix}-SNOW"
  code_signing_config_arn = var.prod_lambda.code_signing_config_arn
  connect_instance_arn    = local.prod_lambda_connect_arn
  ai_agent_source_arn     = var.prod_lambda.ai_agent_source_arn
  execution_role_name     = var.prod_lambda.role_names.snow
  reserved_concurrency    = var.prod_lambda.servicenow.snow_reserved_concurrency
  python_executable       = var.prod_lambda.python_executable
  lambda_vpc              = local.prod_lambda_vpc
  otel_layer_arn          = var.prod_lambda.otel_layer_arn
  common_tags             = local.common_tags

  environment_variables = {
    SN_INSTANCE    = var.prod_lambda.servicenow.instance
    SN_SECRET_NAME = var.prod_lambda.servicenow.secret_name
  }
}

module "silence_guard-prod" {
  count  = 1
  source = "../../modules-prod/silence_guard-prod"

  providers = {
    aws     = aws.us_east_1
    archive = archive
    time    = time
  }

  code_signing_config_arn    = var.prod_lambda.code_signing_config_arn
  connect_instance_arn       = local.prod_lambda_connect_arn
  warmup_scheduler_role_name = var.prod_lambda.role_names.warmup
  lambda_vpc                 = local.prod_lambda_vpc
  otel_layer_arn             = var.prod_lambda.otel_layer_arn
  common_tags                = local.common_tags
}

module "BTSGSD-PROD-US-ServiceNow_Interaction" {
  count  = 1
  source = "../../modules-prod/lambda-servicenow-interaction"

  providers = {
    aws      = aws.us_east_1
    archive  = archive
    external = external
  }

  code_signing_config_arn = var.prod_lambda.code_signing_config_arn
  connect_instance_arn    = local.prod_lambda_connect_arn
  ai_agent_source_arn     = var.prod_lambda.ai_agent_source_arn
  reserved_concurrency    = var.prod_lambda.servicenow.interaction_reserved_concurrency
  python_executable       = var.prod_lambda.python_executable
  lambda_vpc              = local.prod_lambda_vpc
  otel_layer_arn          = var.prod_lambda.otel_layer_arn
  common_tags             = local.common_tags

  environment_variables = {
    SN_INSTANCE = var.prod_lambda.servicenow.instance
  }
}

module "lex_yesno" {
  count  = 1
  source = "../../modules-prod/BTSGSD-lex-yesNo-prod"

  providers = {
    aws = aws.us_east_1
  }

  function_name           = local.prod_lambda_package_names.yesno
  iam_role_name           = var.prod_lambda.role_names.lex_yesno
  log_group_name          = "/aws/lambda/${local.prod_lambda_package_names.yesno}"
  zip_path                = data.archive_file.prod_lambda["yesno"].output_path
  package_hash            = data.archive_file.prod_lambda["yesno"].output_base64sha256
  code_signing_config_arn = var.prod_lambda.code_signing_config_arn
  layer_arn               = var.prod_lambda.otel_layer_arn
  otel_layer_arn          = var.prod_lambda.otel_layer_arn
  lex_bot_alias_arn       = var.prod_lambda.lex.yesno_alias_arn
  lambda_vpc              = local.prod_lambda_vpc
  environment_variables   = local.prod_lex_environment
  common_tags             = local.common_tags
}

module "BTSGSD-PROD-US-UpdateSessionAttributes" {
  count  = 1
  source = "../../modules-prod/UpdateSessionAttributes-prod"

  providers = {
    aws     = aws.us_east_1
    archive = archive
    time    = time
  }

  function_name              = "${local.prod_lambda_prefix}-UpdateSessionAttributes"
  source_file                = "${path.module}/metadata/session-attributes/lambda_function.py"
  zip_path                   = "${path.module}/metadata/lambda/${local.prod_lambda_prefix}-UpdateSessionAttributes.zip"
  code_signing_config_arn    = var.prod_lambda.code_signing_config_arn
  connect_instance_arn       = local.prod_lambda_connect_arn
  assistant_id               = var.prod_lambda.assistant_id
  warmup_scheduler_role_name = var.prod_lambda.role_names.warmup
  lambda_vpc                 = local.prod_lambda_vpc
  otel_layer_arn             = var.prod_lambda.otel_layer_arn
  common_tags                = local.common_tags
}

module "conversion_of_queue_metrics" {
  count  = 1
  source = "../../modules-prod/conversionOfQueueMetrics-prod"

  providers = {
    aws = aws.us_east_1
  }

  function_name           = local.prod_lambda_package_names["queue-metrics"]
  iam_role_name           = var.prod_lambda.role_names.queue_metrics
  log_group_name          = "/aws/lambda/${local.prod_lambda_package_names["queue-metrics"]}"
  zip_path                = data.archive_file.prod_lambda["queue-metrics"].output_path
  package_hash            = data.archive_file.prod_lambda["queue-metrics"].output_base64sha256
  code_signing_config_arn = var.prod_lambda.code_signing_config_arn
  queue_info_table_arn    = var.prod_lambda.queue_metrics.table_arn
  lambda_vpc              = local.prod_lambda_vpc
  otel_layer_arn          = var.prod_lambda.otel_layer_arn
  common_tags             = local.common_tags

  environment_variables = {
    TableName   = var.prod_lambda.queue_metrics.table_name
    LOG_LEVEL   = "DEBUG"
    TTL_SECONDS = "86400"
  }
}

module "BTSGSD-PROD-US-Nextthink_Handoff" {
  count  = 1
  source = "../../modules-prod/lambda-nextthink-handoff"

  providers = {
    aws      = aws.us_east_1
    archive  = archive
    external = external
    time     = time
  }

  code_signing_config_arn = var.prod_lambda.code_signing_config_arn
  execution_role_name     = var.prod_lambda.role_names.nexthink
  secret_name             = var.prod_lambda.nexthink.secret_name
  secret_kms_key_arn      = var.prod_lambda.nexthink.secret_kms_key_arn
  reserved_concurrency    = var.prod_lambda.nexthink.reserved_concurrency
  environment_variables   = var.prod_lambda.nexthink.environment
  python_executable       = var.prod_lambda.python_executable
  otel_layer_arn          = var.prod_lambda.otel_layer_arn
  common_tags             = local.common_tags
}

module "lex_queueflow_callback" {
  count  = 1
  source = "../../modules-prod/BTSGSD-lex-QueueFlow-Callback-prod"

  providers = {
    aws = aws.us_east_1
  }

  function_name           = local.prod_lambda_package_names["queue-callback"]
  iam_role_name           = var.prod_lambda.role_names.lex_callback
  log_group_name          = "/aws/lambda/${local.prod_lambda_package_names["queue-callback"]}"
  zip_path                = data.archive_file.prod_lambda["queue-callback"].output_path
  package_hash            = data.archive_file.prod_lambda["queue-callback"].output_base64sha256
  code_signing_config_arn = var.prod_lambda.code_signing_config_arn
  layer_arn               = var.prod_lambda.otel_layer_arn
  otel_layer_arn          = var.prod_lambda.otel_layer_arn
  lex_bot_alias_arn       = var.prod_lambda.lex.callback_alias_arn
  lambda_vpc              = local.prod_lambda_vpc
  environment_variables   = local.prod_lex_environment
  common_tags             = local.common_tags
}

module "lambda-ctr-survey" {
  count  = 1
  source = "../../modules-prod/lambda-ctr-survey"

  providers = {
    aws     = aws.us_east_1
    archive = archive
  }

  function_name           = "${local.prod_lambda_prefix}-CTR-Survey"
  connect_instance_alias  = local.prod_lambda_connect_alias
  code_signing_config_arn = var.prod_lambda.code_signing_config_arn
  lambda_vpc              = local.prod_lambda_vpc
  otel_layer_arn          = var.prod_lambda.otel_layer_arn
  common_tags             = local.common_tags

  environment_variables = {
    S3_BUCKET         = var.prod_lambda.reporting.bucket_name
    S3_KMS_KEY_ARN    = var.prod_lambda.reporting.kms_key_arn
    S3_PREFIX         = "daily/survey/NORAM"
    BUSINESS_TIMEZONE = "EST"
    LOG_LEVEL         = "INFO"
  }

  depends_on = [module.connect_us_east_1]
}

module "lambda-connect-daily-ctr-export" {
  count  = 1
  source = "../../modules-prod/lambda-connect-daily-ctr-export"

  providers = {
    aws     = aws.us_east_1
    archive = archive
  }

  function_name           = "${local.prod_lambda_prefix}-connect-daily-ctr-export"
  connect_instance_alias  = local.prod_lambda_connect_alias
  s3_bucket_name          = var.prod_lambda.reporting.bucket_name
  deployment_area         = "NORAM"
  code_signing_config_arn = var.prod_lambda.code_signing_config_arn
  lambda_vpc              = local.prod_lambda_vpc
  otel_layer_arn          = var.prod_lambda.otel_layer_arn
  common_tags             = local.common_tags

  depends_on = [module.connect_us_east_1]
}

module "lambda-connect-daily-ctr-consolidation" {
  count  = 1
  source = "../../modules-prod/lambda-connect-daily-ctr-consolidation"

  providers = {
    aws     = aws.us_east_1
    archive = archive
  }

  bucket_name             = var.prod_lambda.reporting.bucket_name
  expected_regions        = var.prod_lambda.reporting.expected_regions
  code_signing_config_arn = var.prod_lambda.code_signing_config_arn
  lambda_vpc              = local.prod_lambda_vpc
}

# This module creates all six BTSGSD-PROD-US-voicemail-* functions.
module "voicemail" {
  count  = 1
  source = "../../modules-prod/voicemail"

  providers = {
    aws     = aws.us_east_1
    awscc   = awscc.us_east_1
    archive = archive
    time    = time
  }

  name_prefix                    = local.prod_lambda_prefix
  instance_arn                   = local.prod_lambda_connect_arn
  voicemail_queue_arn            = var.prod_lambda.voicemail.queue_arn
  beep_prompt_arn                = var.prod_lambda.voicemail.beep_prompt_arn
  prompt_data_table_id           = var.prod_lambda.voicemail.prompt_data_table_id
  prompt_data_table_name         = var.prod_lambda.voicemail.prompt_data_table_name
  connect_recordings_bucket_name = var.prod_lambda.voicemail.connect_recordings_bucket
  associate_ctr_stream           = var.prod_lambda.voicemail.associate_ctr_stream
  associate_agent_events_stream  = var.prod_lambda.voicemail.associate_agent_events_stream
  vmx3_layer_zip_path            = "${path.module}/${var.prod_lambda.voicemail.layer_zip_path}"
  code_signing_config_arn        = var.prod_lambda.code_signing_config_arn
  lambda_vpc                     = local.prod_lambda_vpc
  otel_layer_arn                 = var.prod_lambda.otel_layer_arn
  tags                           = local.common_tags
}
