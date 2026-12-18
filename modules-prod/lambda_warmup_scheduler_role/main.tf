# Shared EventBridge Scheduler role for the Lambda warm-up schedules
# (SNOW, ServiceNow_Interaction, Nextthink_Handoff, silence_guard,
# UpdateSessionAttributes). Dev uses an existing role for this; prod has none,
# so it is created here, once, before the Lambda stage (L02c). The Lambda
# modules look it up by name and each attaches its own inline
# "<function>-warmup-invoke" policy, which allows lambda:InvokeFunction on that
# one function only. This role carries no other permissions.
# Trust policy as in the dev/prod scheduler role
# (lambda-connect-daily-ctr-consolidation, aws_iam_role.scheduler).

terraform {
  required_version = ">= 1.10.0, <= 1.17.3"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.21, <= 6.75.0"
    }
  }
}

variable "name" {
  description = "Role name (BTSGSD-PROD-US-Lambda-Warmup-Scheduler-Role)."
  type        = string
}

variable "tags" {
  description = "Tags for the role."
  type        = map(string)
  default     = {}
}

resource "aws_iam_role" "this" {
  name = var.name
  tags = var.tags

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "scheduler.amazonaws.com" }
    }]
  })
}

output "name" {
  description = "Role name."
  value       = aws_iam_role.this.name
}

output "arn" {
  description = "Role ARN."
  value       = aws_iam_role.this.arn
}
