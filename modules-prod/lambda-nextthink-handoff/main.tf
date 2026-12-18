terraform {
  required_version = ">= 1.10.0, <= 1.17.3"

  required_providers {
    aws      = { source = "hashicorp/aws", version = ">= 5.100.0, <= 6.75.0" }
    archive  = { source = "hashicorp/archive", version = ">= 2.0, <= 2.8.1" }
    external = { source = "hashicorp/external", version = ">= 2.3, <= 2.4.2" }
    time     = { source = "hashicorp/time", version = ">= 0.13, <= 0.14.2" }
  }
}

variable "common_tags" {
  type    = map(string)
  default = {}
}

variable "python_executable" {
  type    = string
  default = "python3"
}

variable "reserved_concurrency" {
  description = "Positive reserved concurrency, or null to use the shared unreserved pool."
  type        = number
  default     = 200
  nullable    = true

  validation {
    condition = var.reserved_concurrency == null ? true : (
      var.reserved_concurrency >= 1 &&
      floor(var.reserved_concurrency) == var.reserved_concurrency
    )
    error_message = "reserved_concurrency must be null or a positive whole number."
  }
}

variable "environment_variables" {
  type    = map(string)
  default = {}
}

variable "secret_kms_key_arn" {
  description = "Customer-managed KMS key ARN, if used by the existing secret."
  type        = string
  default     = null
}

variable "lambda_vpc" {
  description = "Private production subnets and security groups for the Nexthink Lambda. Null = not in a VPC."
  type = object({
    subnet_ids         = list(string)
    security_group_ids = list(string)
  })
  default = null
}

locals {
  function_name = "BTSGSD-PROD-US-Nextthink_Handoff"
  secret_name   = var.secret_name
}

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# Secret ARN built from its name, not looked up, so planning and applying do
# not need the secret to exist yet (Cloud Engineering creates it). "-??????"
# matches the random suffix Secrets Manager adds to every secret ARN.
locals {
  secret_arn = "arn:aws:secretsmanager:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:secret:${local.secret_name}-??????"
}

# Check capacity only when reserving executions.
data "external" "capacity" {
  count = var.reserved_concurrency == null ? 0 : 1

  program = [
    var.python_executable,
    "${path.module}/../lambda-snow-btsgsd-prod/scripts/check_capacity.py"
  ]

  query = {
    region        = data.aws_region.current.region
    account_id    = data.aws_caller_identity.current.account_id
    function_name = local.function_name
  }
}

data "archive_file" "handoff" {
  type        = "zip"
  source_dir  = "${path.module}/src"
  output_path = "${path.root}/metadata/lambda/${local.function_name}.zip"
}

resource "aws_cloudwatch_log_group" "handoff" {
  name              = "/aws/lambda/${local.function_name}"
  retention_in_days = 30
  tags              = var.common_tags
}

# Execution role, created in prod (it no longer exists there to be looked up).
# Trust policy as in the prod/dev modules that create their own Lambda roles;
# its permissions are the policies this module attaches below.
resource "aws_iam_role" "execution" {
  name = var.execution_role_name
  tags = var.common_tags

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "execution" {
  name = "BTSGSD-PROD-US-nextthink-handoff-access"
  role = aws_iam_role.execution.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          Effect   = "Allow"
          Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
          Resource = "${aws_cloudwatch_log_group.handoff.arn}:*"
        },
        {
          Effect   = "Allow"
          Action   = ["secretsmanager:GetSecretValue"]
          Resource = local.secret_arn
        }
      ],
      var.secret_kms_key_arn == null ? [] : [
        {
          Effect   = "Allow"
          Action   = ["kms:Decrypt"]
          Resource = var.secret_kms_key_arn
          # The secret ARN contains a "-??????" wildcard, so it is matched
          # with StringLike; the service check stays an exact match.
          Condition = {
            StringEquals = {
              "kms:ViaService" = "secretsmanager.${data.aws_region.current.region}.amazonaws.com"
            }
            StringLike = {
              "kms:EncryptionContext:SecretARN" = local.secret_arn
            }
          }
        }
      ]
    )
  })
}

# The function runs in the VPC (lambda_vpc), so its role needs the network
# interface permissions of the AWS managed VPC access policy (as SNOW).
resource "aws_iam_role_policy_attachment" "lambda_vpc_access" {
  count      = var.lambda_vpc == null ? 0 : 1
  role       = aws_iam_role.execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

# Allow time for policy propagation before creating the Lambda.
resource "time_sleep" "execution_role_propagation" {
  create_duration = "60s"

  triggers = {
    role_unique_id     = aws_iam_role.execution.unique_id
    trust_policy_hash  = sha256(aws_iam_role.execution.assume_role_policy)
    access_policy_hash = sha256(aws_iam_role_policy.execution.policy)
  }

  depends_on = [
    aws_iam_role_policy.execution,
    aws_iam_role_policy_attachment.lambda_vpc_access,
  ]
}

module "application_signals" {
  source         = "../lambda-application-signals"
  otel_layer_arn = var.otel_layer_arn
  role_name      = aws_iam_role.execution.name
}

# Upload the local ZIP directly to Lambda; no S3 deployment bucket is used.
resource "aws_lambda_function" "handoff" {
  code_signing_config_arn = var.code_signing_config_arn

  layers = [module.application_signals.layer_arn]

  tracing_config {
    mode = "Active"
  }

  function_name                  = local.function_name
  role                           = aws_iam_role.execution.arn
  runtime                        = "python3.13"
  architectures                  = ["x86_64"]
  handler                        = "warmup_wrapper.handler"
  package_type                   = "Zip"
  filename                       = data.archive_file.handoff.output_path
  source_code_hash               = data.archive_file.handoff.output_base64sha256
  publish                        = false
  memory_size                    = 128
  timeout                        = 8
  reserved_concurrent_executions = var.reserved_concurrency == null ? -1 : var.reserved_concurrency
  tags                           = var.common_tags

  ephemeral_storage {
    size = 512
  }

  dynamic "vpc_config" {
    for_each = var.lambda_vpc == null ? [] : [var.lambda_vpc]

    content {
      subnet_ids                  = vpc_config.value.subnet_ids
      security_group_ids          = vpc_config.value.security_group_ids
      ipv6_allowed_for_dual_stack = false
    }
  }

  logging_config {
    log_format = "Text"
    log_group  = aws_cloudwatch_log_group.handoff.name
  }

  environment {
    variables = merge(
      var.environment_variables,
      {
        NEXTHINK_SECRET_NAME = local.secret_name
      },
      module.application_signals.environment_variables,
      {
        ORIGINAL_HANDLER = "lambda_function.lambda_handler"
      }
    )
  }
  lifecycle {
    precondition {
      condition = var.reserved_concurrency == null ? true : (
        tonumber(data.external.capacity[0].result.maximum_reservation) >= var.reserved_concurrency
      )
      error_message = "Requested reserved concurrency exceeds available regional capacity. Increase the quota, release other reservations, or set reserved_concurrency to null."
    }

    precondition {
      condition     = data.archive_file.handoff.output_size <= 50 * 1024 * 1024
      error_message = "Direct Lambda uploads require a ZIP package no larger than 50 MiB."
    }
  }

  depends_on = [time_sleep.execution_role_propagation]
}

output "deployment" {
  value = {
    function_name = aws_lambda_function.handoff.function_name
    function_arn  = aws_lambda_function.handoff.arn
    log_group     = aws_cloudwatch_log_group.handoff.name
  }
}

variable "secret_name" {
  type = string
}

variable "execution_role_name" {
  type = string
}
