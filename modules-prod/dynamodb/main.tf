# Prod copy of v2v_modules/dynamodb (queueInfo table for the queue callback flow).
terraform {
  required_version = "<= 1.17.3"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0, <= 6.75.0"
    }
  }
}

variable "table_name" {
  description = "DynamoDB table name."
  type        = string
  default     = "BTSGSD-PROD-US-queueInfo"
}

variable "kms_key_arn" {
  description = "ARN of an existing customer managed KMS key for table encryption. Null creates a customer managed key for the table (aws_kms_key.this)."
  type        = string
  default     = null
}

# Customer managed key for the table, created unless kms_key_arn is set. The
# default key policy (account root) lets IAM policies grant its use; the
# queue metrics Lambda role allows it through DynamoDB only.
resource "aws_kms_key" "this" {
  count = var.kms_key_arn == null ? 1 : 0

  description             = "Encryption for DynamoDB table ${var.table_name}"
  enable_key_rotation     = true
  deletion_window_in_days = 30
  tags                    = merge(var.tags, { Name = var.table_name })
}

resource "aws_kms_alias" "this" {
  count = var.kms_key_arn == null ? 1 : 0

  name          = "alias/${lower(var.table_name)}"
  target_key_id = aws_kms_key.this[0].key_id
}

locals {
  kms_key_arn = var.kms_key_arn != null ? var.kms_key_arn : aws_kms_key.this[0].arn
}

variable "tags" {
  description = "Extra tags for the table (provider default tags still apply)."
  type        = map(string)
  default     = {}
}

resource "aws_dynamodb_table" "this" {
  name         = var.table_name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "callId"
  table_class  = "STANDARD"

  attribute {
    name = "callId"
    type = "S"
  }

  point_in_time_recovery {
    enabled                 = true
    recovery_period_in_days = 35
  }

  ttl {
    attribute_name = "ttl"
    enabled        = true
  }

  stream_enabled = false

  # Customer managed key: the supplied one, or aws_kms_key.this.
  server_side_encryption {
    enabled     = true
    kms_key_arn = local.kms_key_arn
  }

  deletion_protection_enabled = true

  tags = merge(var.tags, { Name = var.table_name })
}

output "table_name" {
  value = aws_dynamodb_table.this.name
}

output "table_arn" {
  value = aws_dynamodb_table.this.arn
}

output "kms_key_arn" {
  value = local.kms_key_arn
}
