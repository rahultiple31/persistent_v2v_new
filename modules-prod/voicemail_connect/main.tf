# VMX3 voicemail Connect resources for prod-us (layer 9). Split out of
# modules-prod/voicemail/connect.tf. The Lambdas, queue, prompt and data table
# already exist (earlier layers or the Lambda owners) and are looked up by name.
#
# The Voicemail Task View is created here, not with the other views (layer 11),
# because the guided task flow embeds the view ARN.
#
# Flow: Packager starts a task with the basic task flow -> the basic task flow
# sets the agent UI hook to the guided task flow -> the guided task flow calls
# GuidedTaskPresigner and shows the view.

terraform {
  required_version = "<= 1.17.3"
  required_providers {
    aws = {
      source = "hashicorp/aws"
      version = "<= 6.75.0"
    }
    awscc = {
      source = "hashicorp/awscc"
      version = "<= 1.112.0"
    }
  }
}

data "aws_caller_identity" "current" {}

locals {
  account_id  = data.aws_caller_identity.current.account_id
  instance_id = split("/", var.instance_arn)[1]
  assets      = "${path.module}/../voicemail/assets"

  prefix                = "${var.name_prefix}-voicemail"
  task_flow_name        = "${var.name_prefix}-VMX3_Basic_Task_Flow"
  guided_task_flow_name = "${var.name_prefix}-VMX3_Guided_Task_Flow"
  flow_module_name      = "${var.name_prefix}-VMX3_Main_VM_Module"
  task_view_name        = "${var.name_prefix}-Voicemail Task View"

  voicemail_queue_arn    = data.aws_connect_queue.voicemail.arn
  beep_prompt_arn        = data.aws_connect_prompt.beep.arn
  prompt_data_table_id   = element(reverse(split("/", data.aws_cloudformation_stack.prompt_data_table.outputs["DataTableArn"])), 0)
  timestamper_lambda_arn = data.aws_lambda_function.timestamper.arn
  guided_presigner_arn   = data.aws_lambda_function.guided_presigner.arn

  task_flow_content = jsonencode(jsondecode(
    replace(replace(replace(replace(
      file("${local.assets}/VMX3_Basic_Task_Flow.json"),
      "__CUSTOMER_QUEUE_FLOW_ARN__", data.aws_connect_contact_flow.customer_queue.arn),
      "__CUSTOMER_REMAINING_FLOW_ARN__", data.aws_connect_contact_flow.customer_remaining.arn),
      "__GUIDED_TASK_FLOW_ARN__", aws_connect_contact_flow.guided_task.arn),
      "\"__GUIDED_TASK_FLOW_NAME__\"", jsonencode(local.guided_task_flow_name)
    )
  ))

  # The view ARN keeps its ":$LATEST" suffix from the export.
  guided_task_flow_content = jsonencode(jsondecode(
    replace(replace(replace(
      file("${local.assets}/VMX3_Guided_Task_Flow.json"),
      "__VOICEMAIL_TASK_VIEW_ARN__", awscc_connect_view.task.view_arn),
      "\"displayName\": \"__VOICEMAIL_TASK_VIEW_NAME__\"", "\"displayName\": ${jsonencode(local.task_view_name)}"),
      "__GUIDED_PRESIGNER_ARN__", local.guided_presigner_arn
    )
  ))

  flow_module_content = jsonencode(jsondecode(
    replace(replace(replace(replace(replace(
      file("${local.assets}/VMX3_Main_VM_Module.json"),
      "__VOICEMAIL_QUEUE_ARN__", local.voicemail_queue_arn),
      "__VOICEMAIL_BEEP_PROMPT_ARN__", local.beep_prompt_arn),
      "__VOICEMAIL_PROMPT_TABLE_ID__", local.prompt_data_table_id),
      "__VOICEMAIL_TIMESTAMPER_ARN__", local.timestamper_lambda_arn),
      "\"__VOICEMAIL_PROMPT_TABLE_NAME__\"", jsonencode(var.prompt_data_table_name)
    )
  ))

  task_view = jsondecode(file("${local.assets}/Voicemail_Task_View.json"))
}

# -----------------------------------------------------------------------------
# Lookups (no direct references to other layers' modules)
# -----------------------------------------------------------------------------
data "aws_lambda_function" "timestamper" {
  function_name = "${local.prefix}-VoicemailTimestamper"
}

data "aws_lambda_function" "guided_presigner" {
  function_name = "${local.prefix}-GuidedTaskPresigner"
}

data "aws_connect_queue" "voicemail" {
  instance_id = local.instance_id
  name        = var.voicemail_queue_name
}

# Connect's built-in "Beep.wav" prompt (the dev input pointed at the same prompt).
data "aws_connect_prompt" "beep" {
  instance_id = local.instance_id
  name        = var.beep_prompt_name
}

data "aws_cloudformation_stack" "prompt_data_table" {
  name = var.prompt_data_table_stack_name
}

data "aws_connect_contact_flow" "customer_queue" {
  instance_id = local.instance_id
  name        = var.customer_queue_flow_name
}

# Disconnect flow set as the CustomerRemaining event hook in the task flow.
data "aws_connect_contact_flow" "customer_remaining" {
  instance_id = local.instance_id
  name        = var.customer_remaining_flow_name
}

# -----------------------------------------------------------------------------
# Connect invokes the timestamper (flow module) and the presigner (guided flow).
# Off with create_lambda_associations = false when the Lambda owners already
# added them (Lambda rejects a duplicate statement ID at apply).
# -----------------------------------------------------------------------------
resource "aws_lambda_permission" "connect" {
  for_each = var.create_lambda_associations ? {
    timestamper      = data.aws_lambda_function.timestamper.function_name
    guided_presigner = data.aws_lambda_function.guided_presigner.function_name
  } : {}

  statement_id   = "AllowConnect-${local.instance_id}"
  action         = "lambda:InvokeFunction"
  function_name  = each.value
  principal      = "connect.amazonaws.com"
  source_account = local.account_id
  source_arn     = var.instance_arn
}

resource "aws_connect_lambda_function_association" "this" {
  for_each = var.create_lambda_associations ? {
    timestamper      = data.aws_lambda_function.timestamper.arn
    guided_presigner = data.aws_lambda_function.guided_presigner.arn
  } : {}

  instance_id  = local.instance_id
  function_arn = each.value

  depends_on = [aws_lambda_permission.connect]
}

# -----------------------------------------------------------------------------
# View, flows and flow module
# -----------------------------------------------------------------------------
resource "awscc_connect_view" "task" {
  instance_arn = var.instance_arn
  name         = local.task_view_name
  description  = "Voicemail guided task view: caller details, recording player and transcript."
  template     = jsonencode(local.task_view.Template)
  # Cloud Control requires a non-empty Actions list (see modules-prod/voicemail).
  actions = length(local.task_view.Actions) > 0 ? local.task_view.Actions : ["Close"]

  tags = [
    for key, value in merge(var.tags, { Name = local.task_view_name }) : {
      key   = key
      value = value
    }
  ]
}

resource "aws_connect_contact_flow" "guided_task" {
  instance_id = local.instance_id
  name        = local.guided_task_flow_name
  description = "Agent Guide view for voicemail."
  type        = "CONTACT_FLOW"
  content     = local.guided_task_flow_content
  tags        = merge(var.tags, { Name = local.guided_task_flow_name })

  lifecycle {
    precondition {
      condition     = length(regexall("__[A-Z0-9_]+__", local.guided_task_flow_content)) == 0
      error_message = "The guided task flow contains an unresolved template reference."
    }
  }
}

# Task flow started by the Packager for each voicemail. TODO (Lambda owners):
# set the Packager's default_guided_task_flow environment value to this flow ID.
resource "aws_connect_contact_flow" "task" {
  instance_id = local.instance_id
  name        = local.task_flow_name
  description = "Sample basic task flow for voicemail."
  type        = "CONTACT_FLOW"
  content     = local.task_flow_content
  tags        = merge(var.tags, { Name = local.task_flow_name })

  lifecycle {
    precondition {
      condition     = length(regexall("__[A-Z0-9_]+__", local.task_flow_content)) == 0
      error_message = "The task flow contains an unresolved template reference."
    }
  }
}

resource "aws_connect_contact_flow_module" "main" {
  instance_id = local.instance_id
  name        = local.flow_module_name
  description = "Core contact flow module that records the voicemail. Intended to be called from other contact flows. Please make sure that all required attributes for your voicemail delivery model are set prior to invoking this flow."
  content     = local.flow_module_content
  tags        = merge(var.tags, { Name = local.flow_module_name })

  lifecycle {
    precondition {
      condition     = length(regexall("__[A-Z0-9_]+__", local.flow_module_content)) == 0
      error_message = "The voicemail flow module contains an unresolved template reference."
    }
    precondition {
      condition     = startswith(local.voicemail_queue_arn, "${var.instance_arn}/queue/")
      error_message = "The voicemail queue must belong to the target Connect instance."
    }
    precondition {
      condition     = startswith(local.beep_prompt_arn, "${var.instance_arn}/prompt/")
      error_message = "The beep prompt must belong to the target Connect instance."
    }
  }

  depends_on = [aws_connect_lambda_function_association.this]
}

# -----------------------------------------------------------------------------
# Inputs and outputs
# -----------------------------------------------------------------------------
variable "name_prefix" {
  type    = string
  default = "BTSGSD-PROD-US"
}

variable "instance_arn" {
  description = "Prod Connect instance ARN (looked up by alias in the root)."
  type        = string
}

variable "voicemail_queue_name" {
  type    = string
  default = "BTSGSD-PROD-US-VM-QUEUE"
}

variable "beep_prompt_name" {
  type    = string
  default = "Beep.wav"
}

variable "prompt_data_table_name" {
  type    = string
  default = "BTSGSD-PROD-US-PROMPT-DATATABLE"
}

variable "prompt_data_table_stack_name" {
  type    = string
  default = "BTSGSD-PROD-US-SurveyDataTable"
}

variable "customer_queue_flow_name" {
  description = "Customer queue flow used by the basic task flow (the modules-prod/voicemail default)."
  type        = string
  default     = "Default customer queue"
}

variable "customer_remaining_flow_name" {
  description = "Disconnect flow set as the CustomerRemaining event hook in the basic task flow."
  type        = string
  default     = "Sample disconnect flow"
}

variable "create_lambda_associations" {
  description = "Add the Connect invoke permission and instance association for the timestamper and guided presigner."
  type        = bool
  default     = true
}

variable "tags" {
  type    = map(string)
  default = {}
}

output "flow_module_id" {
  value = aws_connect_contact_flow_module.main.contact_flow_module_id
}

output "task_flow_id" {
  description = "Set this as the Packager's default_guided_task_flow."
  value       = aws_connect_contact_flow.task.contact_flow_id
}

output "task_view_arn" {
  value = awscc_connect_view.task.view_arn
}
