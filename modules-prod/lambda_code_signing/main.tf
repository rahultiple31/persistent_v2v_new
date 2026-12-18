# Lambda code signing for prod-us, the same as dev: an AWS Signer profile and
# a Lambda code-signing config in "Warn" mode. As in dev, nothing signs the
# ZIPs: with "Warn", Lambda accepts unsigned code and only logs a warning.
# Copied from the signing part of modules-prod/v2v-foundation (that module is
# not used as a whole: it also creates the endpoint security group, which
# already exists in prod). Stage L02a; the Lambdas (L02c, L08v) find the
# config through scripts/resolve-lambda-code-signing-config.py, by this
# profile name, not through this module's state.

terraform {
  required_version = ">= 1.10.0, <= 1.17.3"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.21, <= 6.75.0"
    }
  }
}

variable "profile_name" {
  description = "AWS Signer profile name (letters, digits and underscores only, so BTSGSD_PROD_US)."
  type        = string
  default     = "BTSGSD_PROD_US"

  validation {
    condition     = can(regex("^[A-Za-z0-9_]{2,64}$", var.profile_name))
    error_message = "profile_name must contain 2-64 letters, digits, or underscores."
  }
}

variable "tags" {
  description = "Tags for the profile and the config."
  type        = map(string)
  default     = {}
}

resource "aws_signer_signing_profile" "lambda" {
  name        = var.profile_name
  platform_id = "AWSLambda-SHA384-ECDSA"
  tags        = merge(var.tags, { Name = var.profile_name })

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

output "signing_profile_name" {
  value = aws_signer_signing_profile.lambda.name
}

output "signing_profile_version_arn" {
  value = aws_signer_signing_profile.lambda.version_arn
}

output "code_signing_config_arn" {
  value = aws_lambda_code_signing_config.lambda.arn
}
