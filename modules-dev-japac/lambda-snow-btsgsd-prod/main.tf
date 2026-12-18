data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

# Only needed when reserving concurrency; skipped when var.reserved_concurrency is null.
data "external" "capacity" {
  count   = var.reserved_concurrency == null ? 0 : 1
  program = [var.python_executable, "${path.module}/scripts/check_capacity.py"]

  query = {
    region        = data.aws_region.current.region
    account_id    = data.aws_caller_identity.current.account_id
    function_name = var.function_name
  }
}

# Package ./src with lambda_function.py and warmup_wrapper.py at the ZIP root.
data "archive_file" "snow" {
  type        = "zip"
  source_dir  = "${path.module}/src"
  output_path = "${path.root}/metadata/lambda/${var.function_name}.zip"
}

resource "aws_cloudwatch_log_group" "snow" {
  name              = "/aws/lambda/${var.function_name}"
  retention_in_days = var.log_retention_days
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

resource "aws_iam_role_policy" "logging" {
  name = "BTSGSD-DEV-JAPAC-snow-cloudwatch-logs"
  role = aws_iam_role.execution.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
      Resource = "${aws_cloudwatch_log_group.snow.arn}:*"
    }]
  })
}

# The function runs in the VPC (lambda_vpc), so its role needs the network
# interface permissions of the AWS managed VPC access policy.
resource "aws_iam_role_policy_attachment" "lambda_vpc_access" {
  count      = var.lambda_vpc == null ? 0 : 1
  role       = aws_iam_role.execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

# The function reads the ServiceNow credentials secret (SN_SECRET_NAME,
# default servicenow/prod in lambda_function.py). The policy names the prod
# secret's exact ARN (it was servicenow/prod-?????? before).
locals {
  sn_secret_arn = "arn:aws:secretsmanager:us-east-1:142737100710:secret:servicenow/prod-kWSj0p"
}

resource "aws_iam_role_policy" "secret" {
  name = "BTSGSD-DEV-JAPAC-snow-secret-read"
  role = aws_iam_role.execution.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = local.sn_secret_arn
    }]
  })
}

module "application_signals" {
  source         = "../lambda-application-signals"
  otel_layer_arn = var.otel_layer_arn
  role_name      = aws_iam_role.execution.name
}

# Upload the local ZIP directly to Lambda; no S3 deployment bucket is used.
resource "aws_lambda_function" "snow" {
  code_signing_config_arn = var.code_signing_config_arn

  layers = [module.application_signals.layer_arn]

  tracing_config {
    mode = "Active"
  }

  function_name                  = var.function_name
  role                           = aws_iam_role.execution.arn
  runtime                        = "python3.13"
  architectures                  = ["x86_64"]
  handler                        = "warmup_wrapper.handler"
  package_type                   = "Zip"
  filename                       = data.archive_file.snow.output_path
  source_code_hash               = data.archive_file.snow.output_base64sha256
  memory_size                    = 512
  timeout                        = 8
  reserved_concurrent_executions = var.reserved_concurrency == null ? -1 : var.reserved_concurrency
  tags                           = var.common_tags
  publish                        = true

  dynamic "vpc_config" {
    for_each = var.lambda_vpc == null ? [] : [var.lambda_vpc]

    content {
      subnet_ids                  = vpc_config.value.subnet_ids
      security_group_ids          = vpc_config.value.security_group_ids
      ipv6_allowed_for_dual_stack = false
    }
  }

  snap_start {
    apply_on = "PublishedVersions"
  }

  ephemeral_storage {
    size = 512
  }

  logging_config {
    log_format = "Text"
    log_group  = aws_cloudwatch_log_group.snow.name
  }

  environment {
    variables = merge(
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
      condition     = data.archive_file.snow.output_size <= 50 * 1024 * 1024
      error_message = "Direct Lambda uploads require a ZIP package no larger than 50 MiB."
    }
  }

  depends_on = [
    aws_iam_role_policy.logging,
    aws_iam_role_policy.secret,
    aws_iam_role_policy_attachment.lambda_vpc_access,
  ]
}

resource "aws_lambda_runtime_management_config" "snow" {
  function_name     = aws_lambda_function.snow.function_name
  update_runtime_on = "Auto"
}

resource "aws_lambda_permission" "snow_connect" {
  statement_id  = "connect-${element(split("/", var.connect_instance_arn), 1)}"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.snow.function_name
  principal     = "connect.amazonaws.com"

  source_account = split(":", var.connect_instance_arn)[4]
  source_arn     = var.connect_instance_arn
}

resource "aws_lambda_permission" "snow_agentcore" {
  statement_id  = "servicenow_btsgsd_v2v_agent"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.snow.function_name
  principal     = "bedrock-agentcore.amazonaws.com"

  source_arn = var.ai_agent_source_arn
}
