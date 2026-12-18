terraform {
  required_version = "<= 1.17.3"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.21.0, <= 6.75.0"
    }
  }
}

variable "name_prefix" {
  description = "Production prefix used for V2V resource names."
  type        = string
}

variable "tags" {
  description = "Common production resource tags."
  type        = map(string)
}

variable "queue_metrics_kms_key" {
  description = "Existing KMS key ID, ARN, or alias for the queue metrics table."
  type        = string
}

variable "network" {
  description = "Existing VPC, Lambda core security group, and interface endpoints."
  type = object({
    vpc_id                        = string
    lambda_core_security_group_id = string
    endpoint_ids                  = map(string)
  })
}

locals {
  reporting_bucket_name = "${lower(var.name_prefix)}-connect-reporting-bucket"
  endpoint_group_name   = "${var.name_prefix}-LAMBDA-endpoint-sg"

  log_groups = {
    "/aws/connect/${var.name_prefix}-ai-agent-logs" = {
      retention = null
      class     = null
    }
    "/aws/lex/${var.name_prefix}-yesNo" = {
      retention = null
      class     = null
    }
    "/aws/lex/${var.name_prefix}-IT-Support_Agent" = {
      retention = 30
      class     = "STANDARD"
    }
    "/aws/lex/${var.name_prefix}-customerQueueFlowBot" = {
      retention = null
      class     = null
    }
  }
}

data "aws_kms_key" "queue_metrics" {
  key_id = var.queue_metrics_kms_key
}

resource "aws_dynamodb_table" "queue_metrics" {
  name                        = "${var.name_prefix}-queueInfo"
  billing_mode                = "PAY_PER_REQUEST"
  hash_key                    = "callId"
  table_class                 = "STANDARD"
  stream_enabled              = false
  deletion_protection_enabled = false
  tags                        = var.tags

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

  server_side_encryption {
    enabled     = true
    kms_key_arn = data.aws_kms_key.queue_metrics.arn
  }
}

resource "aws_cloudwatch_log_group" "v2v" {
  for_each = local.log_groups

  name              = each.key
  retention_in_days = each.value.retention
  log_group_class   = each.value.class
  tags              = var.tags
}

resource "aws_s3_bucket" "reporting" {
  bucket = local.reporting_bucket_name
  tags   = var.tags
}

resource "aws_kms_key" "reporting" {
  description             = "Default S3 encryption for ${local.reporting_bucket_name}"
  enable_key_rotation     = true
  deletion_window_in_days = 30
  tags                    = var.tags
}

resource "aws_kms_alias" "reporting" {
  name          = "alias/${local.reporting_bucket_name}"
  target_key_id = aws_kms_key.reporting.key_id
}

resource "aws_s3_bucket_server_side_encryption_configuration" "reporting" {
  bucket = aws_s3_bucket.reporting.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.reporting.arn
    }
  }
}

resource "aws_signer_signing_profile" "lambda" {
  name        = "BTSGSD_PROD_US"
  platform_id = "AWSLambda-SHA384-ECDSA"
  tags        = merge(var.tags, { Name = "BTSGSD_PROD_US" })

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_lambda_code_signing_config" "lambda" {
  description = "BTFSD-PROD-US"
  tags        = var.tags

  allowed_publishers {
    signing_profile_version_arns = [aws_signer_signing_profile.lambda.version_arn]
  }

  policies {
    untrusted_artifact_on_deployment = "Warn"
  }
}

data "aws_security_group" "lambda_core" {
  id = var.network.lambda_core_security_group_id
}

data "aws_vpc_endpoint" "existing" {
  for_each = var.network.endpoint_ids

  id     = each.value
  vpc_id = var.network.vpc_id
}

resource "aws_security_group" "lambda_endpoint" {
  name        = local.endpoint_group_name
  description = "Interface endpoints for the Connect Lambdas"
  vpc_id      = var.network.vpc_id
  tags        = merge(var.tags, { Name = local.endpoint_group_name })
}

resource "aws_vpc_security_group_ingress_rule" "https_from_lambda" {
  security_group_id            = aws_security_group.lambda_endpoint.id
  referenced_security_group_id = data.aws_security_group.lambda_core.id
  description                  = "HTTPS from Connect Lambdas"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  tags                         = var.tags

  lifecycle {
    precondition {
      condition     = data.aws_security_group.lambda_core.vpc_id == var.network.vpc_id
      error_message = "The Lambda core security group must belong to the production VPC."
    }
  }
}

resource "aws_vpc_endpoint_security_group_association" "lambda" {
  for_each = data.aws_vpc_endpoint.existing

  vpc_endpoint_id             = each.value.id
  security_group_id           = aws_security_group.lambda_endpoint.id
  replace_default_association = false

  lifecycle {
    precondition {
      condition     = each.value.vpc_endpoint_type == "Interface"
      error_message = "Each configured endpoint must be an interface endpoint in the production VPC."
    }
  }
}

output "resources" {
  description = "Identifiers for the reporting, signing, queue metrics, and networking resources."
  value = {
    queue_metrics_table_name = aws_dynamodb_table.queue_metrics.name
    queue_metrics_table_arn  = aws_dynamodb_table.queue_metrics.arn
    reporting_bucket_name    = aws_s3_bucket_server_side_encryption_configuration.reporting.bucket
    reporting_bucket_arn     = aws_s3_bucket.reporting.arn
    reporting_kms_key_arn    = aws_kms_key.reporting.arn
    code_signing_config_arn  = aws_lambda_code_signing_config.lambda.arn
    lambda_endpoint_group_id = aws_security_group.lambda_endpoint.id
  }
}

output "lex_log_group_arns" {
  value = {
    for name, log_group in aws_cloudwatch_log_group.v2v :
    trimprefix(name, "/aws/lex/") => log_group.arn
    if startswith(name, "/aws/lex/")
  }
}
