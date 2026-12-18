# VMX3 voicemail storage for prod-us (layer 2). Split out of modules-prod/voicemail
# because the six voicemail Lambdas already exist in prod and must not be
# created again. Names match modules-prod/voicemail exactly, so the existing
# Lambdas' environment variables (bucket names) keep working.
#
# Differences from modules-prod/voicemail:
#   - S3 Object Lock is NOT enabled (it can never be switched off; dev doesn't use it).
#   - The Lambda role and the VMX3 layer are looked up by name; they are created
#     only when create_lambda_role / create_vmx3_layer is set (scope: "look them
#     up first and create them only if they're missing").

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

data "aws_partition" "current" {}

locals {
  account_id  = data.aws_caller_identity.current.account_id
  partition   = data.aws_partition.current.partition
  instance_id = split("/", var.instance_arn)[1]

  prefix = "${var.name_prefix}-voicemail"

  # S3 bucket names must be lowercase.
  buckets = {
    recording   = lower("${var.name_prefix}-voicemail-recording")
    transcripts = lower("${var.name_prefix}-voicemail-transcript")
  }

  kinesis_stream_name = "${var.name_prefix}-voiceMail"
  kms_alias           = "alias/${local.prefix}"
  role_name           = "${local.prefix}-lambdaRole"
  layer_name          = "${var.name_prefix}-VMX3-Python-Layer"
}

# -----------------------------------------------------------------------------
# KMS key for the buckets
# -----------------------------------------------------------------------------
data "aws_iam_policy_document" "kms" {
  statement {
    sid       = "EnableIAMUserPermissions"
    actions   = ["kms:*"]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = ["arn:${local.partition}:iam::${local.account_id}:root"]
    }
  }
}

resource "aws_kms_key" "voicemail" {
  description             = "${local.prefix} voicemail recordings and transcripts"
  enable_key_rotation     = true
  rotation_period_in_days = 365
  deletion_window_in_days = 30
  policy                  = data.aws_iam_policy_document.kms.json
  tags                    = merge(var.tags, { Name = local.prefix })

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_kms_alias" "voicemail" {
  name          = local.kms_alias
  target_key_id = aws_kms_key.voicemail.key_id
}

# -----------------------------------------------------------------------------
# S3 buckets. NO object_lock_enabled: Object Lock must never be enabled here.
# -----------------------------------------------------------------------------
resource "aws_s3_bucket" "this" {
  for_each = local.buckets

  bucket        = each.value
  force_destroy = false
  tags          = merge(var.tags, { Name = each.value })

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_ownership_controls" "this" {
  for_each = aws_s3_bucket.this
  bucket   = each.value.id

  rule {
    object_ownership = "BucketOwnerPreferred"
  }
}

resource "aws_s3_bucket_public_access_block" "this" {
  for_each = aws_s3_bucket.this
  bucket   = each.value.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ACLs enabled with the owner-only (private) grant, as on the dev buckets.
resource "aws_s3_bucket_acl" "this" {
  for_each = aws_s3_bucket.this
  bucket   = each.value.id
  acl      = "private"

  depends_on = [
    aws_s3_bucket_ownership_controls.this,
    aws_s3_bucket_public_access_block.this,
  ]
}

resource "aws_s3_bucket_versioning" "this" {
  for_each = aws_s3_bucket.this
  bucket   = each.value.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "this" {
  for_each = aws_s3_bucket.this
  bucket   = each.value.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.voicemail.arn
    }
    bucket_key_enabled = true
  }
}

# The EventBridge rules (voicemail_events, layer 5b) react to these events.
resource "aws_s3_bucket_notification" "this" {
  for_each    = aws_s3_bucket.this
  bucket      = each.value.id
  eventbridge = true
}

resource "aws_s3_bucket_lifecycle_configuration" "this" {
  for_each = aws_s3_bucket.this
  bucket   = each.value.id

  rule {
    id     = "V2VDeletePolicy"
    status = "Enabled"

    filter {}

    expiration {
      days = var.recording_expiration_days
    }
  }

  depends_on = [aws_s3_bucket_versioning.this]
}

data "aws_iam_policy_document" "bucket" {
  for_each = aws_s3_bucket.this

  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [each.value.arn, "${each.value.arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "this" {
  for_each = aws_s3_bucket.this
  bucket   = each.value.id
  policy   = data.aws_iam_policy_document.bucket[each.key].json

  depends_on = [aws_s3_bucket_public_access_block.this]
}

# -----------------------------------------------------------------------------
# Kinesis data stream for contact trace records and agent events
# -----------------------------------------------------------------------------
data "aws_connect_instance" "target" {
  instance_id = local.instance_id
}

# Connect writes records with the instance's service-linked role, which needs
# kms:GenerateDataKey on the stream key.
data "aws_iam_policy_document" "kinesis_kms" {
  statement {
    sid       = "EnableIAMUserPermissions"
    actions   = ["kms:*"]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = ["arn:${local.partition}:iam::${local.account_id}:root"]
    }
  }

  statement {
    sid       = "AllowConnectStreaming"
    actions   = ["kms:GenerateDataKey"]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = [data.aws_connect_instance.target.service_role]
    }
  }
}

resource "aws_kms_key" "kinesis" {
  description             = "${local.prefix} contact trace record stream"
  enable_key_rotation     = true
  rotation_period_in_days = 365
  deletion_window_in_days = 30
  policy                  = data.aws_iam_policy_document.kinesis_kms.json
  tags                    = merge(var.tags, { Name = "${local.prefix}-kinesis" })

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_kms_alias" "kinesis" {
  name          = "${local.kms_alias}-kinesis"
  target_key_id = aws_kms_key.kinesis.key_id
}

resource "aws_kinesis_stream" "ctr" {
  name             = local.kinesis_stream_name
  retention_period = 24
  encryption_type  = "KMS"
  kms_key_id       = aws_kms_key.kinesis.arn

  stream_mode_details {
    stream_mode = "ON_DEMAND"
  }

  tags = merge(var.tags, { Name = local.kinesis_stream_name })

  lifecycle {
    prevent_destroy = true
  }
}

# Connect allows one Kinesis stream per record type. If the prod instance
# already streams to another Kinesis stream, Connect rejects this at apply.
resource "aws_connect_instance_storage_config" "ctr" {
  count = var.associate_ctr_stream ? 1 : 0

  instance_id   = local.instance_id
  resource_type = "CONTACT_TRACE_RECORDS"

  storage_config {
    storage_type = "KINESIS_STREAM"

    kinesis_stream_config {
      stream_arn = aws_kinesis_stream.ctr.arn
    }
  }
}

resource "aws_connect_instance_storage_config" "agent_events" {
  count = var.associate_agent_events_stream ? 1 : 0

  instance_id   = local.instance_id
  resource_type = "AGENT_EVENTS"

  storage_config {
    storage_type = "KINESIS_STREAM"

    kinesis_stream_config {
      stream_arn = aws_kinesis_stream.ctr.arn
    }
  }
}

# -----------------------------------------------------------------------------
# Lambda execution role: look up, or create only when it is missing.
# -----------------------------------------------------------------------------
data "aws_iam_role" "lambda" {
  count = var.create_lambda_role ? 0 : 1
  name  = local.role_name
}

data "aws_iam_policy_document" "lambda_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lambda" {
  count = var.create_lambda_role ? 1 : 0

  name               = local.role_name
  description        = "Allows the VMX3 voicemail functions to call AWS services on your behalf."
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
  tags               = merge(var.tags, { Name = local.role_name })
}

data "aws_iam_policy_document" "lambda" {
  count = var.create_lambda_role ? 1 : 0

  statement {
    sid = "connect"
    actions = [
      "connect:DescribeUser",
      "connect:DescribeQueue",
      "connect:GetContactAttributes",
      "connect:UpdateContactAttributes",
      "connect:StartTaskContact",
      "connect:ListUsers",
      "connect:ListUserProficiencies",
      "connect:SearchUsers",
    ]
    resources = [
      var.instance_arn,
      "${var.instance_arn}/queue/*",
      "${var.instance_arn}/user/*",
      "${var.instance_arn}/contact-flow/*",
      "${var.instance_arn}/agent/*",
      "${var.instance_arn}/contact/*",
    ]
  }

  statement {
    sid       = "transcribe"
    actions   = ["transcribe:DeleteTranscriptionJob", "transcribe:StartTranscriptionJob"]
    resources = ["*"]
  }

  statement {
    sid     = "bedrock"
    actions = ["bedrock:InvokeModel", "bedrock:InvokeModelWithResponseStream"]
    resources = [
      "arn:${local.partition}:bedrock:*::foundation-model/*",
      "arn:${local.partition}:bedrock:*:${local.account_id}:inference-profile/*",
    ]
  }

  statement {
    sid       = "kms"
    actions   = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey"]
    resources = [aws_kms_key.voicemail.arn]
  }

  statement {
    sid       = "kmskinesis"
    actions   = ["kms:Decrypt"]
    resources = [aws_kms_key.kinesis.arn]
  }

  statement {
    sid = "kinesis"
    actions = [
      "kinesis:DescribeStream",
      "kinesis:DescribeStreamSummary",
      "kinesis:GetRecords",
      "kinesis:GetShardIterator",
      "kinesis:ListShards",
      "kinesis:ListStreams",
      "kinesis:SubscribeToShard",
    ]
    resources = [aws_kinesis_stream.ctr.arn]
  }

  statement {
    sid       = "s3buckets"
    actions   = ["s3:ListBucket"]
    resources = [for bucket in aws_s3_bucket.this : bucket.arn]
  }

  statement {
    sid = "s3objects"
    actions = [
      "s3:GetObject",
      "s3:GetObjectTagging",
      "s3:PutObject",
      "s3:PutObjectTagging",
    ]
    resources = [for bucket in aws_s3_bucket.this : "${bucket.arn}/*"]
  }

  statement {
    sid       = "connectrecordings"
    actions   = ["s3:GetObject"]
    resources = ["arn:${local.partition}:s3:::${var.connect_recordings_bucket_name}/*"]
  }

  statement {
    sid       = "xray"
    actions   = ["xray:PutTelemetryRecords", "xray:PutTraceSegments"]
    resources = ["*"]
  }
}

resource "aws_iam_policy" "lambda" {
  count = var.create_lambda_role ? 1 : 0

  name        = "${local.role_name}_customerManaged"
  description = "Permissions for the ${local.prefix} functions."
  policy      = data.aws_iam_policy_document.lambda[0].json
  tags        = merge(var.tags, { Name = "${local.role_name}_customerManaged" })

  lifecycle {
    precondition {
      condition     = var.connect_recordings_bucket_name != null
      error_message = "connect_recordings_bucket_name is required when create_lambda_role is true."
    }
  }
}

resource "aws_iam_role_policy_attachment" "lambda" {
  for_each = var.create_lambda_role ? {
    custom      = aws_iam_policy.lambda[0].arn
    basic       = "arn:${local.partition}:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
    app_signals = "arn:${local.partition}:iam::aws:policy/CloudWatchLambdaApplicationSignalsExecutionRolePolicy"
    vpc_access  = "arn:${local.partition}:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
  } : {}

  role       = aws_iam_role.lambda[0].name
  policy_arn = each.value
}

# -----------------------------------------------------------------------------
# VMX3 Python layer: look up the latest version, or create only when missing.
# -----------------------------------------------------------------------------
data "aws_lambda_layer_version" "vmx3" {
  count      = var.create_vmx3_layer ? 0 : 1
  layer_name = local.layer_name
}

resource "aws_lambda_layer_version" "vmx3" {
  count = var.create_vmx3_layer ? 1 : 0

  layer_name          = local.layer_name
  description         = "Provides dependencies code and functions for AWS Lambda functions that power Voicemail Express."
  filename            = var.vmx3_layer_zip_path
  source_code_hash    = filebase64sha256(var.vmx3_layer_zip_path)
  compatible_runtimes = ["python3.13"]
  license_info        = "https://aws.amazon.com/apache-2-0"

  # Keep earlier layer versions when the zip changes.
  skip_destroy = true
}

# -----------------------------------------------------------------------------
# Inputs and outputs
# -----------------------------------------------------------------------------
variable "name_prefix" {
  description = "Name prefix (BTSGSD-PROD-US gives BTSGSD-PROD-US-voicemail-*)."
  type        = string
  default     = "BTSGSD-PROD-US"
}

variable "instance_arn" {
  description = "Prod Connect instance ARN (looked up by alias in the root)."
  type        = string
}

variable "recording_expiration_days" {
  description = "Days before voicemail recordings and transcripts expire."
  type        = number
  default     = 7
}

variable "associate_ctr_stream" {
  description = "Stream contact trace records from the instance to the voiceMail stream."
  type        = bool
  default     = true
}

variable "associate_agent_events_stream" {
  description = "Stream agent events from the instance to the voiceMail stream."
  type        = bool
  default     = true
}

variable "create_lambda_role" {
  description = "Create the voicemail Lambda role. Leave false when it already exists (it is looked up by name)."
  type        = bool
  default     = false
}

variable "connect_recordings_bucket_name" {
  description = "Connect call-recordings bucket the RecordingProcessor reads. Only used when create_lambda_role is true."
  type        = string
  default     = null
}

variable "create_vmx3_layer" {
  description = "Create the VMX3 Python layer. Leave false when it already exists (it is looked up by name)."
  type        = bool
  default     = false
}

variable "vmx3_layer_zip_path" {
  description = "Path to the VMX3 layer ZIP. Only used when create_vmx3_layer is true."
  type        = string
  default     = null
}

variable "tags" {
  type    = map(string)
  default = {}
}

output "recordings_bucket" {
  value = aws_s3_bucket.this["recording"].bucket
}

output "transcripts_bucket" {
  value = aws_s3_bucket.this["transcripts"].bucket
}

output "kinesis_stream_arn" {
  value = aws_kinesis_stream.ctr.arn
}

output "lambda_role_arn" {
  value = var.create_lambda_role ? aws_iam_role.lambda[0].arn : data.aws_iam_role.lambda[0].arn
}

output "layer_version_arn" {
  value = var.create_vmx3_layer ? aws_lambda_layer_version.vmx3[0].arn : data.aws_lambda_layer_version.vmx3[0].arn
}
