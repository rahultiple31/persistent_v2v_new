# Prod copy of v2v_modules/cloudwatch_log_group. Creates one or more log
# groups; Lex conversation logging itself is configured on the bot aliases.
terraform {
  required_version = "<= 1.17.3"
  required_providers {
    aws = {
      source = "hashicorp/aws"
      version = "<= 6.75.0"
    }
  }
}

variable "log_groups" {
  description = "Log groups to create, keyed by a short label. Null values leave the argument unset."
  type = map(object({
    name              = string
    retention_in_days = optional(number)
    kms_key_id        = optional(string)
    log_group_class   = optional(string)
  }))

  validation {
    condition = alltrue([
      for group in values(var.log_groups) :
      group.log_group_class == null || contains(["STANDARD", "INFREQUENT_ACCESS", "DELIVERY"], coalesce(group.log_group_class, "STANDARD"))
    ])
    error_message = "log_group_class must be STANDARD, INFREQUENT_ACCESS or DELIVERY."
  }
}

variable "tags" {
  description = "Tags for the log groups."
  type        = map(string)
  default     = {}
}

resource "aws_cloudwatch_log_group" "this" {
  for_each = var.log_groups

  name              = each.value.name
  retention_in_days = each.value.retention_in_days
  kms_key_id        = each.value.kms_key_id
  log_group_class   = each.value.log_group_class
  tags              = merge(var.tags, { Name = each.value.name })
}

output "arns" {
  description = "Log group ARNs keyed by label."
  value       = { for key, group in aws_cloudwatch_log_group.this : key => group.arn }
}
