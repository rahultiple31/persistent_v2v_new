# Execution role, created in prod (it no longer exists there to be looked up).
# Trust policy as in the prod/dev modules that create their own Lambda roles;
# its permissions are the policies this module attaches below.
resource "aws_iam_role" "lambda_role" {
  name = var.iam_role_name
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

resource "aws_iam_role_policy_attachment" "lambda_vpc_access" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

resource "aws_cloudwatch_log_group" "lambda_logs" {
  name              = var.log_group_name
  retention_in_days = 30
  tags              = var.common_tags
}

resource "aws_iam_role_policy" "lambda_logs" {
  name = "${var.function_name}-logs"
  role = aws_iam_role.lambda_role.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "logs:CreateLogStream",
        "logs:PutLogEvents"
      ]
      Resource = "${aws_cloudwatch_log_group.lambda_logs.arn}:*"
    }]
  })
}

module "application_signals" {
  source         = "../lambda-application-signals"
  otel_layer_arn = var.otel_layer_arn
  role_name      = aws_iam_role.lambda_role.name
}

# Deploy the core security group before planning these Lambda settings.


resource "aws_lambda_function" "lambda" {
  code_signing_config_arn = var.code_signing_config_arn

  tracing_config {
    mode = "Active"
  }

  function_name = var.function_name

  filename         = var.zip_path
  source_code_hash = var.package_hash

  role          = aws_iam_role.lambda_role.arn
  handler       = "lambda_function.lambda_handler"
  runtime       = "python3.13"
  architectures = ["x86_64"]
  package_type  = "Zip"

  memory_size = 128
  timeout     = 3

  ephemeral_storage {
    size = 512
  }

  vpc_config {
    # Lambda derives the VPC from these subnet IDs.
    subnet_ids         = var.lambda_vpc.subnet_ids
    security_group_ids = var.lambda_vpc.security_group_ids

    ipv6_allowed_for_dual_stack = false
  }

  layers = [module.application_signals.layer_arn]

  environment {
    variables = {
      for key, value in merge(
        var.environment_variables,
        module.application_signals.environment_variables,
      ) : key => value
      if !contains([
        "AWS_LAMBDA_EXEC_WRAPPER",
        "OTEL_AWS_APPLICATION_SIGNALS_ENABLED",
      ], key)
    }
  }

  logging_config {
    log_format = "Text"
    log_group  = aws_cloudwatch_log_group.lambda_logs.name
  }

  tags = var.common_tags

  depends_on = [
    aws_iam_role_policy.lambda_logs,
    aws_iam_role_policy_attachment.lambda_vpc_access,
  ]
}

# Configure the Lex alias's Lambda code hook separately.
# Permit Lex V2 invocations from the supplied alias's account without an ARN restriction.
resource "aws_lambda_permission" "lex_invoke" {
  count = var.lex_bot_alias_arn == null ? 0 : 1

  statement_id   = "AllowLexV2Invocation"
  action         = "lambda:InvokeFunction"
  function_name  = aws_lambda_function.lambda.function_name
  principal      = "lexv2.amazonaws.com"
  source_account = split(":", var.lex_bot_alias_arn)[4]
}

variable "package_hash" {
  type = string
}
