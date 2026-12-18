# Preserve historical logs if the exporter already uses the legacy name.
removed {
  from = aws_cloudwatch_log_group.export

  lifecycle {
    destroy = false
  }
}

resource "aws_cloudwatch_log_group" "daily_export" {
  name              = coalesce(var.log_group_name, "/aws/lambda/${var.function_name}")
  retention_in_days = var.log_retention_days
  tags              = local.effective_tags
}
