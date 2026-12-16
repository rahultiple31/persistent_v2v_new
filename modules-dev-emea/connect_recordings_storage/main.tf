# Prod Connect instance storage (stage L02a): the S3 bucket for call
# recordings, chat transcripts and scheduled reports, mapped to the instance.
#
# Security settings:
#   - Block Public Access (all four), ACLs disabled (BucketOwnerEnforced).
#   - SSE-KMS with a dedicated customer-managed key (rotation on), S3 Bucket
#     Key on; Connect also encrypts with the same key (storage config).
#   - Bucket policy denies non-TLS requests and TLS below 1.2.
#   - Versioning on; old versions expire after noncurrent_version_days.
#   - Server access logs to a separate log bucket. It stays SSE-S3 on purpose:
#     S3 server access log delivery does not support default SSE-KMS on the
#     target bucket, so a customer managed key would stop the access logs.
#   - prevent_destroy on the buckets and key; force_destroy off.
#   - No Object Lock (it can never be switched off; PROD_US_SCOPE.md).
# Current recordings are not expired: set recording_retention_days once the
# retention period is agreed.

data "aws_partition" "current" {}
data "aws_caller_identity" "current" {}

data "aws_connect_instance" "this" {
  instance_id = var.instance_id
}

locals {
  partition  = data.aws_partition.current.partition
  account_id = data.aws_caller_identity.current.account_id

  alias      = data.aws_connect_instance.this.instance_alias
  bucket_arn = "arn:${local.partition}:s3:::${var.bucket_name}"
  logs_arn   = "arn:${local.partition}:s3:::${var.access_logs_bucket_name}"

  # Same prefixes the Connect console uses.
  prefixes = {
    CALL_RECORDINGS   = "connect/${local.alias}/CallRecordings"
    CHAT_TRANSCRIPTS  = "connect/${local.alias}/ChatTranscripts"
    SCHEDULED_REPORTS = "connect/${local.alias}/Reports"
  }
}

# --- KMS key ---------------------------------------------------------------

# Account root keeps IAM control of the key. Connect writes with the
# instance's service-linked role, which needs to encrypt with the key.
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

  statement {
    sid = "AllowConnectServiceRole"
    actions = [
      "kms:Encrypt",
      "kms:Decrypt",
      "kms:ReEncrypt*",
      "kms:GenerateDataKey*",
      "kms:DescribeKey",
    ]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = [data.aws_connect_instance.this.service_role]
    }
  }
}

resource "aws_kms_key" "recordings" {
  description             = "Connect call recordings, chat transcripts and reports - ${var.bucket_name}"
  enable_key_rotation     = true
  rotation_period_in_days = 365
  deletion_window_in_days = 30
  policy                  = data.aws_iam_policy_document.kms.json
  tags                    = merge(var.tags, { Name = var.bucket_name })

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_kms_alias" "recordings" {
  name          = "alias/${var.bucket_name}"
  target_key_id = aws_kms_key.recordings.key_id
}

# --- Access log bucket ------------------------------------------------------

resource "aws_s3_bucket" "logs" {
  bucket        = var.access_logs_bucket_name
  force_destroy = false
  tags          = merge(var.tags, { Name = var.access_logs_bucket_name })

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_public_access_block" "logs" {
  bucket = aws_s3_bucket.logs.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "logs" {
  bucket = aws_s3_bucket.logs.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_versioning" "logs" {
  bucket = aws_s3_bucket.logs.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "logs" {
  bucket = aws_s3_bucket.logs.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "logs" {
  bucket = aws_s3_bucket.logs.id

  # Only the access logs expire; other files here (e.g. connect-Prompts/) stay.
  rule {
    id     = "expire-access-logs"
    status = "Enabled"

    filter {
      prefix = "access-logs/"
    }

    expiration {
      days = var.access_log_retention_days
    }
  }

  rule {
    id     = "noncurrent-and-incomplete-uploads"
    status = "Enabled"
    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 30
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  depends_on = [aws_s3_bucket_versioning.logs]
}

# Only the S3 logging service may write, and only for the recordings bucket.
data "aws_iam_policy_document" "logs" {
  statement {
    sid       = "S3ServerAccessLogs"
    actions   = ["s3:PutObject"]
    resources = ["${local.logs_arn}/access-logs/*"]

    principals {
      type        = "Service"
      identifiers = ["logging.s3.amazonaws.com"]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = [local.bucket_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }

  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [local.logs_arn, "${local.logs_arn}/*"]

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

resource "aws_s3_bucket_policy" "logs" {
  bucket = aws_s3_bucket.logs.id
  policy = data.aws_iam_policy_document.logs.json

  depends_on = [aws_s3_bucket_public_access_block.logs]
}

# --- Recordings bucket ------------------------------------------------------

resource "aws_s3_bucket" "recordings" {
  bucket        = var.bucket_name
  force_destroy = false
  tags          = merge(var.tags, { Name = var.bucket_name })

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_public_access_block" "recordings" {
  bucket = aws_s3_bucket.recordings.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "recordings" {
  bucket = aws_s3_bucket.recordings.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_versioning" "recordings" {
  bucket = aws_s3_bucket.recordings.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "recordings" {
  bucket = aws_s3_bucket.recordings.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.recordings.arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "recordings" {
  bucket = aws_s3_bucket.recordings.id

  rule {
    id     = "noncurrent-and-incomplete-uploads"
    status = "Enabled"
    filter {}

    noncurrent_version_expiration {
      noncurrent_days = var.noncurrent_version_days
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  dynamic "rule" {
    for_each = var.recording_retention_days == null ? [] : [var.recording_retention_days]

    content {
      id     = "expire-current-objects"
      status = "Enabled"
      filter {}

      expiration {
        days = rule.value
      }
    }
  }

  depends_on = [aws_s3_bucket_versioning.recordings]
}

resource "aws_s3_bucket_logging" "recordings" {
  bucket        = aws_s3_bucket.recordings.id
  target_bucket = aws_s3_bucket.logs.id
  target_prefix = "access-logs/"

  depends_on = [aws_s3_bucket_policy.logs]
}

data "aws_iam_policy_document" "recordings" {
  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [local.bucket_arn, "${local.bucket_arn}/*"]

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

  statement {
    sid       = "DenyOldTLS"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [local.bucket_arn, "${local.bucket_arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "NumericLessThan"
      variable = "s3:TlsVersion"
      values   = ["1.2"]
    }
  }
}

resource "aws_s3_bucket_policy" "recordings" {
  bucket = aws_s3_bucket.recordings.id
  policy = data.aws_iam_policy_document.recordings.json

  depends_on = [aws_s3_bucket_public_access_block.recordings]
}

# --- Map the bucket to the Connect instance ----------------------------------

# Connect allows one storage config per type. Creating one fails if the
# instance already has that type configured (e.g. from the console).
resource "aws_connect_instance_storage_config" "s3" {
  for_each = toset(var.storage_resource_types)

  instance_id   = var.instance_id
  resource_type = each.value

  storage_config {
    storage_type = "S3"

    s3_config {
      bucket_name   = aws_s3_bucket.recordings.id
      bucket_prefix = local.prefixes[each.value]

      encryption_config {
        encryption_type = "KMS"
        key_id          = aws_kms_key.recordings.arn
      }
    }
  }

  depends_on = [
    aws_s3_bucket_policy.recordings,
    aws_s3_bucket_server_side_encryption_configuration.recordings,
    aws_s3_bucket_public_access_block.recordings,
  ]
}
