resource "aws_iam_role" "execution" {
  for_each = {
    lambda    = "lambda.amazonaws.com"
    scheduler = "scheduler.amazonaws.com"
  }

  name = "${var.function_name}-${each.key}-role"
  tags = local.effective_tags

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = each.value }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_vpc_access" {
  role       = aws_iam_role.execution["lambda"].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

resource "aws_iam_role_policy" "lambda_access" {
  name = "BTSGSD-PROD-US-daily-ctr-export-lambda-access"
  role = aws_iam_role.execution["lambda"].name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "WriteCloudWatchLogs"
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.daily_export.arn}:*"
      },
      {
        Sid    = "ReadAmazonConnectContacts"
        Effect = "Allow"
        Action = [
          "connect:SearchContacts",
          "connect:DescribeContact",
          "connect:GetContactAttributes",
          "connect:DescribeUser",
          "connect:DescribeQueue"
        ]
        Resource = "*"
      },
      {
        Sid      = "WriteDailyCSVToS3"
        Effect   = "Allow"
        Action   = ["s3:PutObject", "s3:AbortMultipartUpload"]
        Resource = "arn:aws:s3:::${var.s3_bucket_name}/${local.s3_prefix_by_area[var.deployment_area]}/*"
      }
    ]
  })
}

resource "aws_iam_role_policy" "scheduler_invoke" {
  name = "BTSGSD-PROD-US-daily-ctr-export-scheduler-invoke"
  role = aws_iam_role.execution["scheduler"].name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["lambda:InvokeFunction"]
      Resource = aws_lambda_function.export.arn
    }]
  })
}
