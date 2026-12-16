# AI agent logs (stage L04): CloudWatch Logs delivery from the Q in Connect
# assistant to an existing log group (created in L02a). Without this the log
# group exists but stays empty. log_type EVENT_LOGS is the Q in Connect
# assistant log type (not verified against the current AWS docs).
# The deploy role needs logs:PutDeliverySource, logs:PutDeliveryDestination,
# logs:CreateDelivery, wisdom:AllowVendedLogDeliveryForResource, and
# logs:PutResourcePolicy (CloudWatch Logs adds a resource policy on the group).
variable "log_group_name" {
  description = "Existing CloudWatch log group for the assistant's AI agent logs. Null leaves logging off."
  type        = string
  default     = null
}

data "aws_cloudwatch_log_group" "agent_logs" {
  count = var.log_group_name != null ? 1 : 0

  name = var.log_group_name
}

resource "aws_cloudwatch_log_delivery_source" "assistant" {
  count = var.log_group_name != null ? 1 : 0

  name         = "${var.agent_name}-assistant-logs"
  log_type     = "EVENT_LOGS"
  resource_arn = "arn:${data.aws_partition.current.partition}:wisdom:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:assistant/${var.assistant_id}"
  tags         = var.tags
}

resource "aws_cloudwatch_log_delivery_destination" "agent_logs" {
  count = var.log_group_name != null ? 1 : 0

  name = "${var.agent_name}-agent-log-group"
  tags = var.tags

  delivery_destination_configuration {
    destination_resource_arn = trimsuffix(data.aws_cloudwatch_log_group.agent_logs[0].arn, ":*")
  }
}

resource "aws_cloudwatch_log_delivery" "assistant" {
  count = var.log_group_name != null ? 1 : 0

  delivery_source_name     = aws_cloudwatch_log_delivery_source.assistant[0].name
  delivery_destination_arn = aws_cloudwatch_log_delivery_destination.agent_logs[0].arn
  tags                     = var.tags
}
