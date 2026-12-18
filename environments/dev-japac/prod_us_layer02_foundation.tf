# Layer 2: foundation (PROD_US_SCOPE.md section 3).
# Each module block is one pipeline choice with its own state file:
#   terraform-state/dev-japac/ap-southeast-1/<module name>/terraform.tfstate
# Stage 2a has no dependencies; stage 2b (iam-ctr) needs the reporting bucket.

data "aws_kms_alias" "queue_info" {
  count    = var.queue_info_kms_key_alias != null ? 1 : 0
  provider = aws.us_east_1
  name     = var.queue_info_kms_key_alias
}

# 2a. DynamoDB BTSGSD-DEV-JAPAC-queueInfo
module "dynamodb" {
  source = "../../modules-dev-japac/dynamodb"

  providers = {
    aws = aws.us_east_1
  }

  table_name  = "${local.prod_name_prefix}-queueInfo"
  kms_key_arn = try(data.aws_kms_alias.queue_info[0].target_key_arn, null)
  tags        = local.prod_tags
}

# 2a. CloudWatch log groups. The yesNo and customerQueueFlowBot groups are
# skipped when D10 says the bots already exist in prod (their groups would exist
# with them). The IT Support group holds its alias's conversation logs (L06).
module "cloudwatch_log_group" {
  source = "../../modules-dev-japac/cloudwatch_log_group"

  providers = {
    aws = aws.us_east_1
  }

  log_groups = merge(
    {
      ai_agent       = { name = local.names.ai_agent_log_group }
      lex_it_support = { name = local.names.it_support_log_group, retention_in_days = 30 }
    },
    var.d10_done_rows_already_in_prod ? {} : {
      lex_yesno          = { name = local.names.yesno_log_group, retention_in_days = 30 }
      lex_customer_queue = { name = local.names.customer_queue_log, retention_in_days = 30 }
    },
  )
  tags = local.prod_tags
}

# 2a. S3 btsgsd-dev-japac-connect-reporting-bucket (no Object Lock)
module "s3_connect_reporting" {
  source = "../../modules-dev-japac/s3_connect_reporting"

  providers = {
    aws = aws.us_east_1
  }

  bucket_name = local.names.reporting_bucket
  tags        = local.prod_tags
}

# 2a. Instance storage: S3 bucket (SSE-KMS, own key) for call recordings, chat
# transcripts and scheduled reports, mapped to the prod instance; plus its
# access-log bucket. The voicemail RecordingProcessor (8v) reads recordings.
# When existing_connect_storage is set, NO storage is associated with the
# instance (storage_resource_types = []): the existing instance already stores
# call recordings, chat transcripts and exported reports in its own bucket
# (amazon-connect-..., key aws/connect), and Connect allows only one S3 storage
# config per type. The module's two buckets and KMS key (created by the first
# dev-japac apply) are kept as they are and stay unused; the instance and every
# layer use the existing bucket. No count: the module keeps its address, so
# nothing is destroyed (the buckets and key have prevent_destroy).
module "connect_recordings_storage" {
  source = "../../modules-dev-japac/connect_recordings_storage"

  providers = {
    aws = aws.us_east_1
  }

  instance_id             = local.prod_instance_id
  bucket_name             = local.names.recordings_bucket
  access_logs_bucket_name = local.names.recordings_logs_bucket
  # 30-day lifecycle on both buckets: old recording versions, and the server
  # access logs (access-logs/ only). Current recordings are kept.
  noncurrent_version_days   = 30
  access_log_retention_days = 30
  tags                      = local.prod_tags

  # Existing storage: associate nothing. Otherwise the module default
  # (CALL_RECORDINGS, CHAT_TRANSCRIPTS, SCHEDULED_REPORTS).
  storage_resource_types = var.existing_connect_storage != null ? [] : ["CALL_RECORDINGS", "CHAT_TRANSCRIPTS", "SCHEDULED_REPORTS"]
}

# 2a. Voicemail buckets (no Object Lock), KMS keys, Kinesis BTSGSD-DEV-JAPAC-voiceMail
# and its instance association; role and layer are looked up unless created.
# Off while voicemail_stack_owner = "lambda_pr" (the Lambda PR creates these;
# see OVERLAP.md).
module "voicemail_storage" {
  count  = var.voicemail_stack_owner == "promotion" ? 1 : 0
  source = "../../modules-dev-japac/voicemail_storage"

  providers = {
    aws = aws.us_east_1
  }

  name_prefix                    = local.prod_name_prefix
  instance_arn                   = local.prod_instance_arn
  associate_ctr_stream           = var.voicemail_associate_ctr_stream
  associate_agent_events_stream  = var.voicemail_associate_agent_events_stream
  create_lambda_role             = var.voicemail_create_lambda_role
  connect_recordings_bucket_name = var.voicemail_connect_recordings_bucket_name
  create_vmx3_layer              = var.voicemail_create_vmx3_layer
  vmx3_layer_zip_path            = var.voicemail_create_vmx3_layer ? abspath("${path.module}/../../v2v_modules/voicemail/layers/vmx3-python-layer.zip") : null
  tags                           = local.prod_tags
}

# 2a. D8: endpoint security group on the five VPC interface endpoints.
module "lambda_endpoint_associations" {
  count  = var.d8_vpc_endpoint_association_enabled ? 1 : 0
  source = "../../modules-dev-japac/lambda_endpoint_associations"

  providers = {
    aws = aws.us_east_1
  }

  vpc_id = var.prod_us_lambda_vpc_id
}

# 2b. IAM policy BTSGSD-DEV-JAPAC-ctr-reporting-policy, attached to the existing
# CTR Lambda roles (module defaults).
module "iam-ctr" {
  source = "../../modules-dev-japac/iam-ctr"

  providers = {
    aws = aws.us_east_1
  }

  policy_name           = "${local.prod_name_prefix}-ctr-reporting-policy"
  reporting_bucket_arn  = data.aws_s3_bucket.reporting.arn
  reporting_kms_key_arn = data.aws_kms_alias.reporting.target_key_arn
}
