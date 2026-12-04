module "lambda-ctr-survey" {
  count  = 1
  source = "../../modules-prod/lambda-ctr-survey"

  providers = {
    aws = aws.us_east_1
  }
  lambda_vpc              = local.prod_lambda_vpc
  otel_layer_arn          = var.prod_us_prod.otel_layer_arn
  connect_instance_alias  = local.prod_instance_alias
  common_tags             = local.prod_tags
  code_signing_config_arn = local.prod_code_signing_arn
  environment_variables   = { S3_BUCKET = local.prod_reporting_bucket, S3_PREFIX = "daily/survey/NORAM", S3_KMS_KEY_ARN = local.prod_reporting_kms_arn, LOG_LEVEL = "INFO" }
  depends_on              = [module.connect_us_east_1]
}

module "lambda-connect-daily-ctr-export" {
  count  = 1
  source = "../../modules-prod/lambda-connect-daily-ctr-export"

  providers = {
    aws = aws.us_east_1
  }
  lambda_vpc              = local.prod_lambda_vpc
  otel_layer_arn          = var.prod_us_prod.otel_layer_arn
  connect_instance_alias  = local.prod_instance_alias
  common_tags             = local.prod_tags
  code_signing_config_arn = local.prod_code_signing_arn
  s3_bucket_name          = local.prod_reporting_bucket
  deployment_area         = "NORAM"
  depends_on              = [module.connect_us_east_1]
}

module "lambda-connect-daily-ctr-consolidation" {
  count  = 1
  source = "../../modules-prod/lambda-connect-daily-ctr-consolidation"

  providers = {
    aws = aws.us_east_1
  }

  code_signing_config_arn = local.prod_code_signing_arn
  lambda_vpc              = local.prod_lambda_vpc
  bucket_name             = local.prod_reporting_bucket
  expected_regions        = var.prod_us_prod.report_source_regions
}

module "iam-ctr" {
  count  = 1
  source = "../../modules-prod/iam-ctr"

  providers = {
    aws = aws.us_east_1
  }
  reporting_bucket_arn  = module.prod_foundation.resources.reporting_bucket_arn
  reporting_kms_key_arn = local.prod_reporting_kms_arn
  depends_on            = [module.lambda-ctr-survey, module.lambda-connect-daily-ctr-export]
  role_names            = toset(["${local.prod_name_prefix}-CTR-Survey-lambda-role", "${local.prod_name_prefix}-connect-daily-ctr-export-lambda-role"])
}

module "monitoring" {
  count  = 1
  source = "../../modules-prod/monitoring"

  providers = {
    aws = aws.us_east_1
  }

  topic_name             = "${local.prod_name_prefix}-alerts"
  alert_email_addresses  = var.prod_us_prod.monitoring_alert_email_addresses
  connect_instance_alias = local.prod_instance_alias
  gateway_stack_name     = "${local.prod_name_prefix}-AgentCore-DefaultGateway"
  lambda_alarms          = local.monitoring_lambda_alarms
  contact_flow_alarms    = local.monitoring_contact_flow_alarms
  queue_alarms           = local.monitoring_queue_alarms
  tags                   = merge(local.prod_tags, local.monitoring_alarm_tags)
  depends_on             = [module.agentcore_gateway, module.connect_resources, module.btsgsd-Main-IB-Flow, module.voicemail, module.lex_bot, module.lambda-ctr-survey, module.lambda-connect-daily-ctr-export, module.lambda-connect-daily-ctr-consolidation, module.BTSGSD-PROD-US-SNOW, module.BTSGSD-PROD-US-ServiceNow_Interaction, module.BTSGSD-PROD-US-Nextthink_Handoff, module.views_lambda, module.iam-ctr]
}

locals {
  monitoring_alarm_tags = {
    App     = "AbbVie-ServiceDesk"
    Owner   = "ContactCenter"
    Service = "IVA"
  }
  monitoring_lambda_alarms = {
    "BTSGSD-PROD-US-connect-daily-ctr-consolidation"  = { alarm_label = "btsgsd-prod-us-east-1-connect-daily-ctr-consolidation" }
    "BTSGSD-PROD-US-connect-daily-ctr-export"         = { alarm_label = "btsgsd-prod-us-east-1-connect-daily-ctr-export" }
    "BTSGSD-PROD-US-conversionOfQueueMetrics"         = { alarm_label = "conversionOfQueueMetrics-prod" }
    "BTSGSD-PROD-US-CTR-Survey"                       = { alarm_label = "btsgsd-prod-us-east-1-CTR-Survey" }
    "BTSGSD-PROD-US-lex-QueueFlow-Callback"           = { alarm_label = "BTSGSD-lex-QueueFlow-Callback-prod" }
    "BTSGSD-PROD-US-lex-yesNo"                        = { alarm_label = "BTSGSD-lex-yesNo-prod" }
    "BTSGSD-PROD-US-Nextthink_Handoff"                = { alarm_label = "Nextthink_Handoff_btsgsd-prod" }
    "BTSGSD-PROD-US-ServiceNow_Interaction"           = { alarm_label = "ServiceNow_Interaction_btsgsd-prod" }
    "BTSGSD-PROD-US-silence_guard"                    = { alarm_label = "NonSSO-silence_guard-prod" }
    "BTSGSD-PROD-US-SNOW"                             = { alarm_label = "SNOW_btsgsd-prod" }
    "BTSGSD-PROD-US-UpdateSessionAttributes"          = { alarm_label = "UpdateSessionAttributes-prod" }
    "BTSGSD-PROD-US-views"                            = { alarm_label = "BTSGSD-Abbvie-views-Prod" }
    "BTSGSD-PROD-US-voicemail-GuidedTaskPresigner"    = { alarm_label = "VMX3-GuidedTaskPresigner-btsgsd-prod-us-east-1" }
    "BTSGSD-PROD-US-voicemail-Packager"               = { alarm_label = "VMX3-Packager-btsgsd-prod-us-east-1" }
    "BTSGSD-PROD-US-voicemail-RecordingProcessor"     = { alarm_label = "VMX3-RecordingProcessor-btsgsd-prod-us-east-1" }
    "BTSGSD-PROD-US-voicemail-TranscribeErrorHandler" = { alarm_label = "VMX3-TranscribeErrorHandler-btsgsd-prod-us-east-1" }
    "BTSGSD-PROD-US-voicemail-Transcriber"            = { alarm_label = "VMX3-Transcriber-btsgsd-prod-us-east-1" }
    "BTSGSD-PROD-US-voicemail-VoicemailTimestamper"   = { alarm_label = "VMX3-VoicemailTimestamper-btsgsd-prod-us-east-1" }
  }
  monitoring_contact_flow_alarms = {
    "BTSGSD-PROD-US-Main-IB-Flow" = { alarm_label = "btsgsd-Main-IB-Flow" }
    "BTSGSD-PROD-US-SurveyFlow"   = { alarm_label = "BTSGSD-AIAgent-SurveyFlow" }
    "BTSGSD-PROD-US-Views"        = { alarm_label = "AbbVie_Views" }
  }
  monitoring_queue_alarms = {
    "BTSGSD-PROD-LATAM-MAIN-QUEUE"     = { alarm_label = "BTSGSD-PROD-SSO-LATAM-MAIN-QUEUE" }
    "BTSGSD-PROD-LATAM-OUT-QUEUE"      = { alarm_label = "BTSGSD-PROD-SSO-LATAM-OUT-QUEUE" }
    (var.prod_us_prod.main_queue_name) = { alarm_label = "BTSGSD-PROD-SSO-US-MAIN-QUEUE-SPACE" }
    "BTSGSD-PROD-US-MAIN-QUEUE"        = { alarm_label = "BTSGSD-PROD-SSO-US-MAIN-QUEUE" }
    "BTSGSD-PROD-US-OUT-QUEUE"         = { alarm_label = "BTSGSD-PROD-SSO-US-OUT-QUEUE" }
    "BTSGSD-PROD-US-VM-QUEUE"          = { alarm_label = "BTSGSD-PROD-SSO-US-VM-QUEUE" }
  }
}
