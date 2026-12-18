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

# Same policies as the dev role. No inline access policy: logs come from
# AWSLambdaVPCAccessExecutionRole, and Connect, S3 and the reporting KMS key
# from BTSGSD-DEV-JAPAC-ctr-reporting-policy (module iam-ctr, stage L02b).
# X-Ray: this tracer policy (as the Lambda console creates in dev) instead of
# AWSXRayDaemonWriteAccess.
resource "aws_iam_policy" "tracer" {
  name = "AWSLambdaTracerAccessExecutionRole-${var.function_name}"
  tags = local.effective_tags

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["xray:PutTraceSegments", "xray:PutTelemetryRecords"]
      Resource = ["*"]
    }]
  })
}

resource "aws_iam_role_policy_attachment" "tracer" {
  role       = aws_iam_role.execution["lambda"].name
  policy_arn = aws_iam_policy.tracer.arn
}

resource "aws_iam_role_policy" "scheduler_invoke" {
  name = "BTSGSD-DEV-JAPAC-ctr-survey-scheduler-invoke"
  role = aws_iam_role.execution["scheduler"].name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["lambda:InvokeFunction"]
      Resource = aws_lambda_function.survey.arn
    }]
  })
}
