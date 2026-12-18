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

resource "aws_iam_role_policy" "scheduler_invoke" {
  name = "BTSGSD-DEV-JAPAC-daily-ctr-export-scheduler-invoke"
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
