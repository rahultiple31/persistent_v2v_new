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

resource "aws_iam_role_policy" "lambda_access" {
  name = "${var.function_name}-permissions"
  role = aws_iam_role.lambda_role.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "dynamodb:GetItem",
          "dynamodb:UpdateItem"
        ]
        Resource = var.queue_info_table_arn
      },
      {
        # queueInfo is encrypted with a customer managed key (module dynamodb).
        # Only through DynamoDB, in this account.
        Effect   = "Allow"
        Action   = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey*", "kms:DescribeKey"]
        Resource = "arn:aws:kms:${split(":", var.queue_info_table_arn)[3]}:${split(":", var.queue_info_table_arn)[4]}:key/*"
        Condition = {
          StringEquals = {
            "kms:ViaService"    = "dynamodb.${split(":", var.queue_info_table_arn)[3]}.amazonaws.com"
            "kms:CallerAccount" = split(":", var.queue_info_table_arn)[4]
          }
        }
      },
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "${aws_cloudwatch_log_group.lambda_logs.arn}:*"
      }
    ]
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

  layers = [module.application_signals.layer_arn]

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
  timeout     = 7

  ephemeral_storage {
    size = 512
  }

  vpc_config {
    # Lambda derives the VPC from these subnet IDs.
    subnet_ids         = var.lambda_vpc.subnet_ids
    security_group_ids = var.lambda_vpc.security_group_ids

    ipv6_allowed_for_dual_stack = false
  }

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
    aws_iam_role_policy.lambda_access,
    aws_iam_role_policy_attachment.lambda_vpc_access,
  ]
}

variable "package_hash" {
  type = string
}
