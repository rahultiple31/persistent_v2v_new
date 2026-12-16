locals {
  function_name  = "BTSGSD-PROD-US-connect-daily-ctr-consolidation"
  scheduler_name = "BTSGSD-PROD-US-ACD-Daily-Consolidation"
  bucket_name    = var.bucket_name
}

data "aws_partition" "current" {}
data "aws_region" "current" {}
data "aws_caller_identity" "current" {}

data "archive_file" "lambda" {
  type             = "zip"
  source_file      = "${path.module}/src/lambda_function.py"
  output_file_mode = "0644"
  output_path      = "${path.root}/metadata/lambda/${local.function_name}.zip"
}

resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${local.function_name}"
  retention_in_days = 30
}

resource "aws_iam_role" "lambda" {
  name = "${local.function_name}-lambda-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "lambda" {
  name = "${local.function_name}-access"
  role = aws_iam_role.lambda.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "WriteLogs"
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.lambda.arn}:*"
      },
      # The two log statements below are on the dev role.
      {
        Sid      = "CreateLogGroups"
        Effect   = "Allow"
        Action   = ["logs:CreateLogGroup"]
        Resource = "arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:*"
      },
      {
        Sid      = "WriteApplicationSignalsLogs"
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "arn:${data.aws_partition.current.partition}:logs:*:*:log-group:/aws/application-signals/data:*"
      },
      {
        Sid      = "ListSourceFiles"
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = "arn:${data.aws_partition.current.partition}:s3:::${local.bucket_name}"
        Condition = {
          StringLike = {
            "s3:prefix" = ["daily/acd/*", "daily/survey/*"]
          }
        }
      },
      {
        Sid    = "ReadSourceFiles"
        Effect = "Allow"
        Action = ["s3:GetObject"]
        Resource = [
          "arn:${data.aws_partition.current.partition}:s3:::${local.bucket_name}/daily/acd/*",
          "arn:${data.aws_partition.current.partition}:s3:::${local.bucket_name}/daily/survey/*"
        ]
      },
      {
        Sid      = "WriteConsolidatedFiles"
        Effect   = "Allow"
        Action   = ["s3:PutObject", "s3:AbortMultipartUpload"]
        Resource = "arn:${data.aws_partition.current.partition}:s3:::${local.bucket_name}/consolidated/*"
      },
      {
        Sid      = "UseS3KmsKey"
        Effect   = "Allow"
        Action   = ["kms:GenerateDataKey", "kms:Decrypt"]
        Resource = "arn:${data.aws_partition.current.partition}:kms:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:key/*"
        Condition = {
          StringEquals = {
            "kms:ViaService"    = "s3.${data.aws_region.current.region}.amazonaws.com"
            "kms:CallerAccount" = data.aws_caller_identity.current.account_id
          }
        }
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_vpc_access" {
  role       = aws_iam_role.lambda.name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

# Deploy the core security group before planning these Lambda settings.


resource "aws_lambda_function" "consolidation" {
  function_name           = local.function_name
  role                    = aws_iam_role.lambda.arn
  runtime                 = "python3.14"
  handler                 = "lambda_function.lambda_handler"
  architectures           = ["arm64"]
  memory_size             = 2048
  timeout                 = 900
  package_type            = "Zip"
  filename                = data.archive_file.lambda.output_path
  source_code_hash        = data.archive_file.lambda.output_base64sha256
  code_signing_config_arn = var.code_signing_config_arn

  ephemeral_storage {
    size = 4096
  }

  vpc_config {
    # Lambda derives the VPC from these subnet IDs.
    subnet_ids         = var.lambda_vpc.subnet_ids
    security_group_ids = var.lambda_vpc.security_group_ids

    ipv6_allowed_for_dual_stack = false
  }

  environment {
    variables = {
      ACD_SOURCE_PREFIX       = "daily/acd/"
      ADD_SOURCE_COLUMNS      = "FALSE"
      BUSINESS_TIMEZONE       = "EST"
      CSV_ENCODING            = "utf-8-sig"
      EXPECTED_REGIONS        = join(",", sort(tolist(var.expected_regions)))
      FAIL_IF_REGION_MISSING  = "FALSE"
      OUTPUT_PREFIX           = "consolidated/"
      REPORT_BUCKET           = local.bucket_name
      REPORT_DATE_OFFSET_DAYS = "1"
      S3_REGION               = data.aws_region.prod_us.region
      SURVEY_SOURCE_PREFIX    = "daily/survey/"
    }
  }

  depends_on = [
    aws_cloudwatch_log_group.lambda,
    aws_iam_role_policy.lambda,
    aws_iam_role_policy_attachment.lambda_vpc_access,
  ]
}

resource "aws_iam_role" "scheduler" {
  name = "${local.function_name}-scheduler-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "scheduler.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "scheduler" {
  name = "${local.function_name}-invoke"
  role = aws_iam_role.scheduler.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "lambda:InvokeFunction"
      Resource = aws_lambda_function.consolidation.arn
    }]
  })
}

resource "aws_scheduler_schedule" "consolidation" {
  name                         = local.scheduler_name
  schedule_expression          = "cron(0 2 * * ? *)"
  schedule_expression_timezone = "America/Chicago"

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = aws_lambda_function.consolidation.arn
    role_arn = aws_iam_role.scheduler.arn
    # jsonencode escapes < and > (as \u003c, \u003e); Scheduler only replaces
    # the literal <aws.scheduler.scheduled-time>, so undo the escaping.
    input = replace(replace(jsonencode({
      scheduled_time = "<aws.scheduler.scheduled-time>"
      reportType     = "ALL"
    }), "\\u003c", "<"), "\\u003e", ">")
  }

  depends_on = [aws_iam_role_policy.scheduler]
}

data "aws_region" "prod_us" {}
variable "bucket_name" {
  type = string
}

variable "expected_regions" {
  type = set(string)
}
