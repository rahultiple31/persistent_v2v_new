# Q in Connect assistant ("AI domain") for a Connect instance.
# Prod copy of aws_cloudformation_stack.dev_ai_domain in
# environments/v2v-dev/main.tf: one CloudFormation stack with
#   - AWS::Wisdom::Assistant (type AGENT), with no knowledge base, and
#   - AWS::Connect::IntegrationAssociation (WISDOM_ASSISTANT), which links the
#     assistant to the instance.
# Later layers find the assistant through that association
# (scripts/resolve-connect-ai-assistant.py), not through this module's state.
# An instance can have only one WISDOM_ASSISTANT association, so this fails
# if the instance already has an assistant.

terraform {
  required_version = ">= 1.10.0, <= 1.17.3"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.21, <= 6.75.0"
    }
  }
}

variable "name_prefix" {
  description = "Name prefix; the stack and the assistant are both named <name_prefix>-ai-domain."
  type        = string
}

variable "instance_arn" {
  description = "ARN of the Connect instance to associate the assistant with (CloudFormation needs the ARN, not the ID)."
  type        = string

  validation {
    condition     = can(regex("^arn:aws:connect:[a-z0-9-]+:[0-9]{12}:instance/[0-9a-f-]{36}$", var.instance_arn))
    error_message = "instance_arn must be a Connect instance ARN."
  }
}

variable "description" {
  description = "Assistant description."
  type        = string
  default     = "AI agent domain for the prod Amazon Connect instance."
}

variable "kms_key_arn" {
  description = "Optional customer managed KMS key for the assistant. Null uses an AWS owned key (as dev does)."
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags for the stack and the assistant."
  type        = map(string)
  default     = {}
}

locals {
  name = "${var.name_prefix}-ai-domain"

  assistant_properties = merge(
    {
      Name        = local.name
      Description = var.description
      Type        = "AGENT"
      Tags        = [for key, value in var.tags : { Key = key, Value = value }]
    },
    var.kms_key_arn == null ? {} : {
      ServerSideEncryptionConfiguration = { KmsKeyId = var.kms_key_arn }
    }
  )
}

resource "aws_cloudformation_stack" "this" {
  name = local.name
  tags = var.tags

  template_body = jsonencode({
    AWSTemplateFormatVersion = "2010-09-09"
    Resources = {
      Assistant = {
        Type       = "AWS::Wisdom::Assistant"
        Properties = local.assistant_properties
      }
      ConnectAssociation = {
        Type = "AWS::Connect::IntegrationAssociation"
        Properties = {
          InstanceId      = var.instance_arn
          IntegrationType = "WISDOM_ASSISTANT"
          IntegrationArn  = { "Fn::GetAtt" = ["Assistant", "AssistantArn"] }
        }
      }
    }
    Outputs = {
      DomainName         = { Value = local.name }
      AssistantId        = { Value = { Ref = "Assistant" } }
      AssistantArn       = { Value = { "Fn::GetAtt" = ["Assistant", "AssistantArn"] } }
      ConnectInstanceArn = { Value = var.instance_arn }
    }
  })
}

output "stack_name" {
  description = "CloudFormation stack name."
  value       = aws_cloudformation_stack.this.name
}

output "assistant_id" {
  description = "Q in Connect assistant ID."
  value       = aws_cloudformation_stack.this.outputs["AssistantId"]
}

output "assistant_arn" {
  description = "Q in Connect assistant ARN."
  value       = aws_cloudformation_stack.this.outputs["AssistantArn"]
}
