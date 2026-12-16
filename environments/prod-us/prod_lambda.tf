# Generated function ZIPs go under metadata/lambda. Keep them available at
# the same relative paths when applying a saved plan
# (pipelines/prod-us-deploy-all.yml carries them from the plan job to the
# apply job in the plan artifact).
# Supply the existing production VMX3 dependency layer through
# prod_lambda.voicemail.layer_zip_path.
#
# Each module here has its own state file and is planned with -target, so
# nothing here may reference another root module: the instance and the core
# security group are looked up by name, and values that earlier promotion
# layers create (queueInfo table, reporting bucket/key, VM queue, prompt data
# table, Q in Connect assistant) are looked up unless set in prod_lambda.

locals {
  prod_lambda_prefix = "BTSGSD-PROD-US"

  # IAM roles. Prod has no BTSGSD-* roles, so these are CREATED: each
  # execution role by its Lambda module (name = "<function name>-role", the
  # pattern of the prod modules that already create theirs), and the shared
  # warm-up scheduler role by module "lambda_warmup_scheduler_role" (stage
  # L02a), which the five warm-up schedules look up by name.
  prod_lambda_role_names = {
    snow          = "${local.prod_lambda_prefix}-SNOW-role"
    nexthink      = "${local.prod_lambda_prefix}-Nextthink_Handoff-role"
    queue_metrics = "${local.prod_lambda_prefix}-conversionOfQueueMetrics-role"
    lex_yesno     = "${local.prod_lambda_prefix}-lex-yesNo-role"
    lex_callback  = "${local.prod_lambda_prefix}-lex-QueueFlow-Callback-role"
    warmup        = "${local.prod_lambda_prefix}-Lambda-Warmup-Scheduler-Role"
  }

  # Code signing, same as dev: config in "Warn" mode, ZIPs not signed. The
  # config is created in stage L02a (module "lambda_code_signing") and found
  # here by its signing profile name, unless an ARN is set in prod_lambda.
  prod_lambda_signing_profile_name = "BTSGSD_PROD_US"
  prod_lambda_code_signing_config_arn = coalesce(
    var.prod_lambda.code_signing_config_arn,
    try(data.external.prod_lambda_code_signing[0].result.code_signing_config_arn, null)
  )

  # Same alias the promotion layers use (prod_us_lookups.tf).
  prod_lambda_connect_alias = local.prod_connect_instance_alias

  # Instance found by alias (data.aws_connect_instance.prod), not
  # module.connect_us_east_1.
  prod_lambda_connect_arn = local.prod_instance_arn

  prod_lambda_vpc = {
    subnet_ids = sort(tolist(var.prod_us_lambda_subnet_ids))

    security_group_ids = distinct(concat(
      [data.aws_security_group.prod_lambda_core.id],
      var.prod_lambda.additional_security_group_ids
    ))
  }

  # SNOW and Nextthink_Handoff: core-sg plus internet-sg (HTTPS to ServiceNow /
  # Nexthink through the central firewall).
  prod_lambda_vpc_internet = {
    subnet_ids = local.prod_lambda_vpc.subnet_ids

    security_group_ids = distinct(concat(
      local.prod_lambda_vpc.security_group_ids,
      [data.aws_security_group.prod_lambda_internet.id]
    ))
  }

  # Q in Connect assistant (stage L04a or pre-existing), found through the
  # instance's WISDOM_ASSISTANT association unless set in prod_lambda.
  prod_lambda_assistant_id = coalesce(
    var.prod_lambda.assistant_id,
    try(data.external.prod_lambda_ai_assistant[0].result.assistant_id, null)
  )
  # Every AI agent (and version) on that assistant, as in v2v-dev.
  prod_lambda_ai_agent_source_arn = coalesce(
    var.prod_lambda.ai_agent_source_arn,
    try("${replace(data.external.prod_lambda_ai_assistant[0].result.assistant_arn, ":assistant/", ":ai-agent/")}/*", null)
  )

  # Layer 2a: queueInfo table and reporting bucket / KMS key.
  prod_lambda_queue_info_table_name = coalesce(var.prod_lambda.queue_metrics.table_name, "${local.prod_name_prefix}-queueInfo")
  prod_lambda_queue_info_table_arn = coalesce(
    var.prod_lambda.queue_metrics.table_arn,
    try(data.aws_dynamodb_table.prod_lambda_queue_info[0].arn, null)
  )
  prod_lambda_reporting_bucket = coalesce(var.prod_lambda.reporting.bucket_name, local.names.reporting_bucket)
  prod_lambda_reporting_kms_key_arn = coalesce(
    var.prod_lambda.reporting.kms_key_arn,
    try(data.aws_kms_alias.prod_lambda_reporting[0].target_key_arn, null)
  )

  # Layers 7 and 8: VM queue, Beep prompt and PROMPT-DATATABLE (voicemail only).
  prod_lambda_vm_queue_arn = coalesce(
    var.prod_lambda.voicemail.queue_arn,
    try(data.aws_connect_queue.prod_lambda_voicemail[0].arn, null)
  )
  prod_lambda_beep_prompt_arn = coalesce(
    var.prod_lambda.voicemail.beep_prompt_arn,
    try(data.aws_connect_prompt.prod_lambda_beep[0].arn, null)
  )
  prod_lambda_prompt_table_id = coalesce(
    var.prod_lambda.voicemail.prompt_data_table_id,
    try(element(reverse(split("/", data.aws_cloudformation_stack.prod_lambda_prompt_table[0].outputs["DataTableArn"])), 0), null)
  )

  prod_lambda_package_names = {
    yesno            = "${local.prod_lambda_prefix}-lex-yesNo"
    "queue-callback" = "${local.prod_lambda_prefix}-lex-QueueFlow-Callback"
    "queue-metrics"  = "${local.prod_lambda_prefix}-conversionOfQueueMetrics"
  }

  prod_lex_environment = {
    LOWER_THRESHOLD = "0.4"
    UPPER_THRESHOLD = "0.7"
    LOG_LEVEL       = "INFO" # lex-yesNo and lex-QueueFlow-Callback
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
  code_signing_config_arn = local.prod_lambda_code_signing_config_arn
  connect_instance_arn    = local.prod_lambda_connect_arn
  ai_agent_source_arn     = local.prod_lambda_ai_agent_source_arn
  execution_role_name     = local.prod_lambda_role_names.snow
  reserved_concurrency    = var.prod_lambda.servicenow.snow_reserved_concurrency
  python_executable       = var.prod_lambda.python_executable
  lambda_vpc              = local.prod_lambda_vpc_internet
  otel_layer_arn          = var.prod_lambda.otel_layer_arn
  common_tags             = local.common_tags

  environment_variables = {
    SN_INSTANCE    = var.prod_lambda.servicenow.instance
    SN_SECRET_NAME = var.prod_lambda.servicenow.secret_name
    LOG_LEVEL      = "INFO"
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

  code_signing_config_arn    = local.prod_lambda_code_signing_config_arn
  connect_instance_arn       = local.prod_lambda_connect_arn
  warmup_scheduler_role_name = local.prod_lambda_role_names.warmup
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

  code_signing_config_arn = local.prod_lambda_code_signing_config_arn
  connect_instance_arn    = local.prod_lambda_connect_arn
  ai_agent_source_arn     = local.prod_lambda_ai_agent_source_arn
  reserved_concurrency    = var.prod_lambda.servicenow.interaction_reserved_concurrency
  python_executable       = var.prod_lambda.python_executable
  lambda_vpc              = local.prod_lambda_vpc
  otel_layer_arn          = var.prod_lambda.otel_layer_arn
  common_tags             = local.common_tags

  environment_variables = {
    SN_INSTANCE = var.prod_lambda.servicenow.instance
    LOG_LEVEL   = "INFO"
  }
}

module "lex_yesno" {
  count  = 1
  source = "../../modules-prod/BTSGSD-lex-yesNo-prod"

  providers = {
    aws = aws.us_east_1
  }

  function_name           = local.prod_lambda_package_names.yesno
  iam_role_name           = local.prod_lambda_role_names.lex_yesno
  log_group_name          = "/aws/lambda/${local.prod_lambda_package_names.yesno}"
  zip_path                = data.archive_file.prod_lambda["yesno"].output_path
  package_hash            = data.archive_file.prod_lambda["yesno"].output_base64sha256
  code_signing_config_arn = local.prod_lambda_code_signing_config_arn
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
  code_signing_config_arn    = local.prod_lambda_code_signing_config_arn
  connect_instance_arn       = local.prod_lambda_connect_arn
  assistant_id               = local.prod_lambda_assistant_id
  warmup_scheduler_role_name = local.prod_lambda_role_names.warmup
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
  iam_role_name           = local.prod_lambda_role_names.queue_metrics
  log_group_name          = "/aws/lambda/${local.prod_lambda_package_names["queue-metrics"]}"
  zip_path                = data.archive_file.prod_lambda["queue-metrics"].output_path
  package_hash            = data.archive_file.prod_lambda["queue-metrics"].output_base64sha256
  code_signing_config_arn = local.prod_lambda_code_signing_config_arn
  queue_info_table_arn    = local.prod_lambda_queue_info_table_arn
  lambda_vpc              = local.prod_lambda_vpc
  otel_layer_arn          = var.prod_lambda.otel_layer_arn
  common_tags             = local.common_tags

  environment_variables = {
    TableName   = local.prod_lambda_queue_info_table_name
    LOG_LEVEL   = "INFO"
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

  code_signing_config_arn = local.prod_lambda_code_signing_config_arn
  execution_role_name     = local.prod_lambda_role_names.nexthink
  secret_name             = var.prod_lambda.nexthink.secret_name
  secret_kms_key_arn      = var.prod_lambda.nexthink.secret_kms_key_arn
  reserved_concurrency    = var.prod_lambda.nexthink.reserved_concurrency
  environment_variables   = merge({ LOG_LEVEL = "INFO" }, var.prod_lambda.nexthink.environment)
  python_executable       = var.prod_lambda.python_executable
  lambda_vpc              = local.prod_lambda_vpc_internet
  otel_layer_arn          = var.prod_lambda.otel_layer_arn
  common_tags             = local.common_tags
}

# Views Lambda (BTSGSD-PROD-US-views), used by the Views flow (layer 12a), which
# Main-IB-Flow uses as its default agent UI. Not one of the 17 workbook Lambdas,
# but the flow can't be created without it. The module creates its own
# least-privilege role (logs, VPC access, connect:DescribeContact on this
# instance). The module adds the core security group itself, so only the
# additional groups are passed here (passing local.prod_lambda_vpc would list
# the core group twice).
module "views_lambda" {
  count  = 1
  source = "../../modules-prod/views_lambda"

  providers = {
    aws     = aws.us_east_1
    archive = archive
    time    = time
  }

  function_name              = var.views_lambda_name
  connect_instance_arn       = local.prod_lambda_connect_arn
  vpc_id                     = var.prod_us_lambda_vpc_id
  subnet_ids                 = local.prod_lambda_vpc.subnet_ids
  security_group_ids         = var.prod_lambda.additional_security_group_ids
  core_security_group_name   = data.aws_security_group.prod_lambda_core.name
  warmup_scheduler_role_name = local.prod_lambda_role_names.warmup
  code_signing_config_arn    = local.prod_lambda_code_signing_config_arn
  otel_layer_arn             = var.prod_lambda.otel_layer_arn
  common_tags                = local.common_tags
}

module "lex_queueflow_callback" {
  count  = 1
  source = "../../modules-prod/BTSGSD-lex-QueueFlow-Callback-prod"

  providers = {
    aws = aws.us_east_1
  }

  function_name           = local.prod_lambda_package_names["queue-callback"]
  iam_role_name           = local.prod_lambda_role_names.lex_callback
  log_group_name          = "/aws/lambda/${local.prod_lambda_package_names["queue-callback"]}"
  zip_path                = data.archive_file.prod_lambda["queue-callback"].output_path
  package_hash            = data.archive_file.prod_lambda["queue-callback"].output_base64sha256
  code_signing_config_arn = local.prod_lambda_code_signing_config_arn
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
  code_signing_config_arn = local.prod_lambda_code_signing_config_arn
  lambda_vpc              = local.prod_lambda_vpc
  otel_layer_arn          = var.prod_lambda.otel_layer_arn
  common_tags             = local.common_tags

  environment_variables = {
    S3_BUCKET         = local.prod_lambda_reporting_bucket
    S3_PREFIX         = "daily/survey/NORAM"
    BUSINESS_TIMEZONE = "EST"
    LOG_LEVEL         = "INFO"
  }

  # The instance is a lookup (local.prod_lambda_connect_arn), so no
  # depends_on on module.connect_us_east_1 is needed.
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
  s3_bucket_name          = local.prod_lambda_reporting_bucket
  deployment_area         = "NORAM"
  code_signing_config_arn = local.prod_lambda_code_signing_config_arn
  lambda_vpc              = local.prod_lambda_vpc
  otel_layer_arn          = var.prod_lambda.otel_layer_arn
  common_tags             = local.common_tags

  # The instance is a lookup (local.prod_lambda_connect_arn), so no
  # depends_on on module.connect_us_east_1 is needed.
}

module "lambda-connect-daily-ctr-consolidation" {
  count  = 1
  source = "../../modules-prod/lambda-connect-daily-ctr-consolidation"

  providers = {
    aws     = aws.us_east_1
    archive = archive
  }

  bucket_name             = local.prod_lambda_reporting_bucket
  expected_regions        = var.prod_lambda.reporting.expected_regions
  code_signing_config_arn = local.prod_lambda_code_signing_config_arn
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
  voicemail_queue_arn            = local.prod_lambda_vm_queue_arn
  beep_prompt_arn                = local.prod_lambda_beep_prompt_arn
  prompt_data_table_id           = local.prod_lambda_prompt_table_id
  prompt_data_table_name         = var.prod_lambda.voicemail.prompt_data_table_name
  connect_recordings_bucket_name = data.aws_s3_bucket.prod_lambda_recordings.id
  connect_recordings_kms_key_arn = data.aws_kms_alias.prod_lambda_recordings.target_key_arn
  associate_ctr_stream           = var.prod_lambda.voicemail.associate_ctr_stream
  associate_agent_events_stream  = var.prod_lambda.voicemail.associate_agent_events_stream
  vmx3_layer_zip_path            = "${path.module}/${var.prod_lambda.voicemail.layer_zip_path}"
  code_signing_config_arn        = local.prod_lambda_code_signing_config_arn
  lambda_vpc                     = local.prod_lambda_vpc
  otel_layer_arn                 = var.prod_lambda.otel_layer_arn
  tags                           = local.common_tags
}

# Shared warm-up scheduler role (stage L02a, before the Lambdas in L02c).
# SNOW, ServiceNow_Interaction and Nextthink_Handoff look it up by the same
# name in their scheduler.tf; silence_guard and UpdateSessionAttributes get
# the name through warmup_scheduler_role_name.
module "lambda_warmup_scheduler_role" {
  source = "../../modules-prod/lambda_warmup_scheduler_role"

  providers = {
    aws = aws.us_east_1
  }

  name = local.prod_lambda_role_names.warmup
  tags = local.common_tags
}

# Lambda code signing (stage L02a, before the Lambdas): signing profile
# BTSGSD_PROD_US and a code-signing config in "Warn" mode, as in dev.
module "lambda_code_signing" {
  source = "../../modules-prod/lambda_code_signing"

  providers = {
    aws = aws.us_east_1
  }

  profile_name = local.prod_lambda_signing_profile_name
  tags         = local.common_tags
}
