data "aws_iam_role" "warmup_scheduler" {
  name = "BTSGSD-DEV-JAPAC-Lambda-Warmup-Scheduler-Role" # created by module lambda_warmup_scheduler_role (stage L02a)
}

resource "aws_iam_role_policy" "warmup_scheduler_invoke" {
  name = "BTSGSD-DEV-JAPAC-ServiceNow_Interaction-warmup-invoke"
  role = data.aws_iam_role.warmup_scheduler.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["lambda:InvokeFunction"]
      Resource = aws_lambda_function.interaction.arn
    }]
  })
}

resource "aws_scheduler_schedule" "warmup" {
  name                = "BTSGSD-DEV-JAPAC-ServiceNow_Interaction-warmup"
  group_name          = "default"
  schedule_expression = "rate(1 hour)"
  state               = "ENABLED"

  flexible_time_window {
    mode = "OFF"
  }

  target {
    # BTSGSD-DEV-JAPAC-ServiceNow_Interaction
    arn      = aws_lambda_function.interaction.arn
    role_arn = data.aws_iam_role.warmup_scheduler.arn

    input = jsonencode({
      warmup = true
    })

    retry_policy {
      maximum_event_age_in_seconds = 86400
      maximum_retry_attempts       = 185
    }
  }

  depends_on = [aws_iam_role_policy.warmup_scheduler_invoke]
}
