# Lets the Connect instance invoke existing Lambdas (looked up by name) and
# adds them to the instance's Lambda list. prod-us uses it for the queue
# metrics Lambda, which no other prod module associates (dev did this in the
# root: aws_lambda_permission.queue_metrics_connect).

terraform {
  required_version = "<= 1.17.3"
  required_providers {
    aws = {
      source = "hashicorp/aws"
      version = "<= 6.75.0"
    }
  }
}

variable "instance_arn" {
  description = "Prod Connect instance ARN."
  type        = string
}

variable "function_names" {
  description = "Existing Lambda function names to associate with the instance."
  type        = set(string)
}

locals {
  instance_id = split("/", var.instance_arn)[1]
}

data "aws_lambda_function" "this" {
  for_each      = var.function_names
  function_name = each.value
}

resource "aws_lambda_permission" "connect" {
  for_each = var.function_names

  statement_id   = "connect-${local.instance_id}"
  action         = "lambda:InvokeFunction"
  function_name  = data.aws_lambda_function.this[each.key].function_name
  principal      = "connect.amazonaws.com"
  source_arn     = var.instance_arn
  source_account = split(":", var.instance_arn)[4]
}

resource "aws_connect_lambda_function_association" "this" {
  for_each = var.function_names

  instance_id  = local.instance_id
  function_arn = data.aws_lambda_function.this[each.key].arn

  depends_on = [aws_lambda_permission.connect]
}

output "function_arns" {
  value = { for name, function in data.aws_lambda_function.this : name => function.arn }
}
