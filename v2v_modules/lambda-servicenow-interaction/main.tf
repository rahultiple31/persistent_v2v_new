terraform {
  required_version = ">= 1.10.0, <= 1.17.3"

  required_providers {
    aws      = { source = "hashicorp/aws", version = ">= 5.100.0, <= 6.75.0" }
    archive  = { source = "hashicorp/archive", version = ">= 2.0, <= 2.8.1" }
    external = { source = "hashicorp/external", version = ">= 2.3, <= 2.4.2" }
  }
}

variable "common_tags" {
  type    = map(string)
  default = {}
}

variable "environment_variables" {
  type    = map(string)
  default = {}
}

variable "python_executable" {
  type    = string
  default = "python3"
}

variable "connect_instance_arn" {
  description = "V2V Connect instance allowed to invoke the Lambda."
  type        = string
  validation {
    condition     = can(regex("^arn:[^:]+:connect:[^:]+:[0-9]{12}:instance/[0-9a-f-]{36}$", var.connect_instance_arn))
    error_message = "connect_instance_arn must be a Connect instance ARN."
  }
}

variable "ai_agent_source_arn" {
  description = "AI agent ARN, wildcards allowed, granted invoke through Bedrock AgentCore (the V2V assistant's agents)."
  type        = string
  validation {
    condition     = can(regex("^arn:[^:]+:wisdom:[^:]+:[0-9]{12}:ai-agent/[0-9a-f-]{36}/", var.ai_agent_source_arn))
    error_message = "ai_agent_source_arn must be an AI agent ARN on a Q in Connect assistant."
  }
}

variable "reserved_concurrency" {
  description = "Positive reserved concurrency, or null to use the shared unreserved pool."
  type        = number
  default     = 100
  nullable    = true

  validation {
    condition = var.reserved_concurrency == null ? true : (
      var.reserved_concurrency >= 1 &&
      floor(var.reserved_concurrency) == var.reserved_concurrency
    )
    error_message = "reserved_concurrency must be null or a positive whole number."
  }
}

locals {
  function_name = "BTSGSD-V2V-US-ServiceNow_Interaction"
}

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# Check capacity only when reserving executions.
data "external" "capacity" {
  count = var.reserved_concurrency == null ? 0 : 1

  program = [
    var.python_executable,
    "${path.module}/../lambda-snow-btsgsd-dev/scripts/check_capacity.py"
  ]

  query = {
    region        = data.aws_region.current.region
    account_id    = data.aws_caller_identity.current.account_id
    function_name = local.function_name
  }
}

# Packages lambda_function.py and warmup_wrapper.py at the ZIP root.
data "archive_file" "interaction" {
  type        = "zip"
  source_dir  = "${path.module}/src"
  output_path = "${path.root}/metadata/lambda-servicenow-interaction/${local.function_name}.zip"
}

resource "aws_cloudwatch_log_group" "interaction" {
  name              = "/aws/lambda/${local.function_name}"
  retention_in_days = 90
  tags              = var.common_tags
}

resource "aws_iam_role" "execution" {
  name = "${local.function_name}-role"
  tags = var.common_tags

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_vpc_access" {
  role       = aws_iam_role.execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

resource "aws_iam_role_policy" "logging" {
  name = "BTSGSD-V2V-US-servicenow-interaction-logging"
  role = aws_iam_role.execution.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
      Resource = "${aws_cloudwatch_log_group.interaction.arn}:*"
    }]
  })
}

module "application_signals" {
  source    = "../lambda-application-signals"
  role_name = aws_iam_role.execution.name
}

# Deploy the core security group before planning these Lambda settings.
data "aws_security_group" "lambda_core" {
  name   = "BTSGSD-DEV-US-LAMBDA-core-sg"
  vpc_id = "vpc-0f2abb3d6596a0487"
}

# Upload the local ZIP directly to Lambda; no S3 deployment bucket is used.
resource "aws_lambda_function" "interaction" {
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
  filename                       = data.archive_file.interaction.output_path
  source_code_hash               = data.archive_file.interaction.output_base64sha256
  publish                        = false
  memory_size                    = 512
  timeout                        = 8
  reserved_concurrent_executions = var.reserved_concurrency == null ? -1 : var.reserved_concurrency
  tags                           = var.common_tags

  ephemeral_storage {
    size = 512
  }

  vpc_config {
    # VPC: vpc-0f2abb3d6596a0487 (abv-vpc-accas-dev-vpc).
    # Lambda derives the VPC from these subnet IDs.
    subnet_ids = [
      "subnet-0c29b5f2c41c73d89", # us-east-1a: abv-vpc-accas-dev-app-a
      "subnet-0fe7a72e5cef073ad", # us-east-1b: abv-vpc-accas-dev-app-b
    ]

    security_group_ids = [
      "sg-0e77977e08fb0dedb", # BTSGSD-US-IVA-Internal-SG
      data.aws_security_group.lambda_core.id,
    ]

    ipv6_allowed_for_dual_stack = false
  }

  logging_config {
    log_format = "Text"
    log_group  = aws_cloudwatch_log_group.interaction.name
  }

  environment {
    variables = merge(
      {
        SN_INSTANCE = "abbvienowdev"
        SN_CTI_RULE = "cti_gsd"
      },
      var.environment_variables,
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
      condition     = data.archive_file.interaction.output_size <= 50 * 1024 * 1024
      error_message = "Direct Lambda uploads require a ZIP package no larger than 50 MiB."
    }
  }

  depends_on = [
    aws_iam_role_policy.logging,
    aws_iam_role_policy_attachment.lambda_vpc_access,
  ]
}

resource "aws_lambda_permission" "interaction_connect" {
  statement_id  = "connect-${element(split("/", var.connect_instance_arn), 1)}"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.interaction.function_name
  principal     = "connect.amazonaws.com"

  source_account = split(":", var.connect_instance_arn)[4]
  source_arn     = var.connect_instance_arn
}

resource "aws_lambda_permission" "interaction_agentcore" {
  statement_id  = "servicenow_interaction_btsgsd_v2v_agent"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.interaction.function_name
  principal     = "bedrock-agentcore.amazonaws.com"

  source_arn = var.ai_agent_source_arn
}

output "deployment" {
  value = {
    function_name = aws_lambda_function.interaction.function_name
    function_arn  = aws_lambda_function.interaction.arn
    log_group     = aws_cloudwatch_log_group.interaction.name
  }
}
