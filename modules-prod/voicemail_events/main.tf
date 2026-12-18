# VMX3 voicemail EventBridge rules for prod-us (layer 5b). Split out of
# modules-prod/voicemail: the Lambdas and buckets already exist and are looked
# up by name. Patterns are copied from modules-prod/voicemail/events.tf.

terraform {
  required_version = "<= 1.17.3"
  required_providers {
    aws = {
      source = "hashicorp/aws"
      version = "<= 6.75.0"
    }
  }
}

data "aws_caller_identity" "current" {}

locals {
  prefix = "${var.name_prefix}-voicemail"

  function_names = {
    for key in ["Packager", "Transcriber", "TranscribeErrorHandler", "RecordingProcessor"] :
    key => "${local.prefix}-${key}"
  }

  recordings_bucket_name  = lower("${var.name_prefix}-voicemail-recording")
  transcripts_bucket_name = lower("${var.name_prefix}-voicemail-transcript")

  rules = {
    PackagerRule = {
      function = "Packager"
      pattern = {
        source        = ["aws.s3"]
        "detail-type" = ["Object Created"]
        detail        = { bucket = { name = [data.aws_s3_bucket.this["transcripts"].bucket] } }
      }
    }
    TranscriberRule = {
      function = "Transcriber"
      pattern = {
        source        = ["aws.s3"]
        "detail-type" = ["Object Created"]
        detail        = { bucket = { name = [data.aws_s3_bucket.this["recording"].bucket] } }
      }
    }
    TranscribeErrorHandlerRule = {
      function = "TranscribeErrorHandler"
      pattern = {
        source        = ["aws.transcribe"]
        "detail-type" = ["Transcribe Job State Change"]
        detail = {
          TranscriptionJobName   = [{ prefix = "vmx3_" }]
          TranscriptionJobStatus = ["FAILED"]
        }
      }
    }
  }

  # S3 invoke permissions (both scoped to the transcript bucket, as in modules-prod/voicemail).
  s3_invoke_permissions = var.create_s3_invoke_permissions ? {
    Transcriber = { sid = "AllowS3-TranscriptBucket", bucket = "transcripts" }
    Packager    = { sid = "AllowS3-TranscriptBucket", bucket = "transcripts" }
  } : {}
}

# Existing prod resources (created by voicemail_storage and the Lambda owners).
data "aws_lambda_function" "this" {
  for_each      = local.function_names
  function_name = each.value
}

data "aws_s3_bucket" "this" {
  for_each = {
    recording   = local.recordings_bucket_name
    transcripts = local.transcripts_bucket_name
  }
  bucket = each.value
}

data "aws_kinesis_stream" "ctr" {
  count = var.create_recording_processor_mapping ? 1 : 0
  name  = "${var.name_prefix}-voiceMail"
}

resource "aws_cloudwatch_event_rule" "this" {
  for_each = local.rules

  name           = "${local.prefix}-${each.key}"
  event_bus_name = "default"
  state          = "ENABLED"
  event_pattern  = jsonencode(each.value.pattern)
  tags           = merge(var.tags, { Name = "${local.prefix}-${each.key}" })
}

resource "aws_cloudwatch_event_target" "this" {
  for_each = local.rules

  rule           = aws_cloudwatch_event_rule.this[each.key].name
  event_bus_name = "default"
  target_id      = each.value.function
  arn            = data.aws_lambda_function.this[each.value.function].arn
}

resource "aws_lambda_permission" "events" {
  for_each = local.rules

  statement_id  = "AllowEventBridge-${each.key}"
  action        = "lambda:InvokeFunction"
  function_name = data.aws_lambda_function.this[each.value.function].function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.this[each.key].arn
}

resource "aws_lambda_permission" "s3" {
  for_each = local.s3_invoke_permissions

  statement_id   = each.value.sid
  action         = "lambda:InvokeFunction"
  function_name  = data.aws_lambda_function.this[each.key].function_name
  principal      = "s3.amazonaws.com"
  source_account = data.aws_caller_identity.current.account_id
  source_arn     = data.aws_s3_bucket.this[each.value.bucket].arn
}

# RecordingProcessor reads VMX3 contact trace records from the stream. Off by
# default: it may already have been created with the Lambda (check first).
resource "aws_lambda_event_source_mapping" "recording_processor" {
  count = var.create_recording_processor_mapping ? 1 : 0

  function_name                      = data.aws_lambda_function.this["RecordingProcessor"].arn
  event_source_arn                   = data.aws_kinesis_stream.ctr[0].arn
  starting_position                  = "LATEST"
  batch_size                         = 1
  maximum_batching_window_in_seconds = 0
  parallelization_factor             = 1
  bisect_batch_on_function_error     = true
  maximum_retry_attempts             = 3
  maximum_record_age_in_seconds      = -1

  filter_criteria {
    filter {
      pattern = jsonencode({
        data = {
          Attributes = { vmx3_flag = ["1"] }
          Recordings = { ParticipantType = ["IVR"] }
          Agent      = [null]
        }
      })
    }
  }
}

variable "name_prefix" {
  type    = string
  default = "BTSGSD-PROD-US"
}

variable "create_s3_invoke_permissions" {
  description = "Add the S3 invoke permissions to Transcriber and Packager (as in modules-prod/voicemail)."
  type        = bool
  default     = true
}

variable "create_recording_processor_mapping" {
  description = "Create the Kinesis -> RecordingProcessor event source mapping. TODO: check whether the Lambda owners already created it."
  type        = bool
  default     = false
}

variable "tags" {
  type    = map(string)
  default = {}
}

output "rule_arns" {
  value = { for key, rule in aws_cloudwatch_event_rule.this : key => rule.arn }
}
