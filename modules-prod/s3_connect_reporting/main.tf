# Prod copy of v2v_modules/s3_connect_reporting + s3_bucket_encryption.
# S3 Object Lock is deliberately NOT enabled: it can never be switched off,
# and the dev bucket does not use it. Versioning stays on, as in dev.
terraform {
  required_version = ">= 1.10.0, <= 1.17.3"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.100.0, <= 6.75.0"
    }
  }
}

variable "bucket_name" {
  description = "S3 bucket name for Connect reporting."
  type        = string
  default     = "btsgsd-prod-us-connect-reporting-bucket"
}

variable "tags" {
  description = "Tags for the bucket and its KMS key."
  type        = map(string)
  default     = {}
}

data "aws_partition" "current" {}

resource "aws_s3_bucket" "reporting" {
  bucket        = var.bucket_name
  force_destroy = false
  tags          = merge(var.tags, { Name = var.bucket_name })

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_public_access_block" "reporting" {
  bucket = aws_s3_bucket.reporting.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "reporting" {
  bucket = aws_s3_bucket.reporting.id

  versioning_configuration {
    status = "Enabled"
  }
}

# Retention. The report Lambdas overwrite the same file names every day
# (daily/acd/<area>/, daily/survey/<area>/, consolidated/), so each run leaves
# the previous file as a noncurrent version: those expire after 30 days.
# Current files are kept (each is replaced by the next run).
resource "aws_s3_bucket_lifecycle_configuration" "reporting" {
  bucket = aws_s3_bucket.reporting.id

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

  depends_on = [aws_s3_bucket_versioning.reporting]
}

resource "aws_kms_key" "reporting" {
  description             = "Default S3 encryption for ${var.bucket_name}"
  enable_key_rotation     = true
  deletion_window_in_days = 30
  tags                    = merge(var.tags, { Name = var.bucket_name })
}

resource "aws_kms_alias" "reporting" {
  name          = "alias/${var.bucket_name}"
  target_key_id = aws_kms_key.reporting.key_id
}

resource "aws_s3_bucket_server_side_encryption_configuration" "reporting" {
  bucket = aws_s3_bucket.reporting.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.reporting.arn
    }

    # S3 Bucket Key: fewer KMS requests. Applies to new objects; the KMS
    # encryption context becomes the bucket ARN (no policy here depends on it).
    bucket_key_enabled = true
  }
}

# Folders, as in dev: connect/daily-interactions/, consolidated/
# (consolidation Lambda output), and daily/acd/<area>/ (CTR export) and
# daily/survey/<area>/ (survey Lambda) for the EMEA, JAPAC and NORAM areas.
resource "aws_s3_object" "folder" {
  for_each = toset(concat(
    ["connect/", "connect/daily-interactions/", "consolidated/", "daily/", "daily/acd/", "daily/survey/"],
    [for area in ["EMEA", "JAPAC", "NORAM"] : "daily/acd/${area}/"],
    [for area in ["EMEA", "JAPAC", "NORAM"] : "daily/survey/${area}/"],
  ))

  bucket  = aws_s3_bucket.reporting.id
  key     = each.value
  content = ""
  tags    = var.tags

  # Encrypted with the bucket default (the KMS key above).
  depends_on = [aws_s3_bucket_server_side_encryption_configuration.reporting]
}

data "aws_iam_policy_document" "reporting" {
  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]
    resources = [
      "arn:${data.aws_partition.current.partition}:s3:::${var.bucket_name}",
      "arn:${data.aws_partition.current.partition}:s3:::${var.bucket_name}/*",
    ]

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

resource "aws_s3_bucket_policy" "reporting" {
  bucket = aws_s3_bucket.reporting.id
  policy = data.aws_iam_policy_document.reporting.json

  depends_on = [aws_s3_bucket_public_access_block.reporting]
}

output "bucket_name" {
  value = aws_s3_bucket.reporting.bucket
}

output "kms_key_arn" {
  description = "KMS key ARN used for reporting bucket default encryption."
  value       = aws_kms_key.reporting.arn
}

output "kms_alias" {
  value = aws_kms_alias.reporting.name
}
