# Render the voicemail flows with resources from the production Connect instance.
#
# Flow: Packager starts a task with the basic task flow -> the basic task flow
# sets the agent UI hook to the guided task flow -> the guided task flow calls
# GuidedTaskPresigner (role-signed URL, no access keys) and shows the view.

locals {

  # Known at plan time so the rendered content can be reviewed.
  timestamper_function_arn = "arn:${local.partition}:lambda:${local.region}:${local.account_id}:function:${local.function_names["VoicemailTimestamper"]}"
  guided_presigner_arn     = "arn:${local.partition}:lambda:${local.region}:${local.account_id}:function:${local.function_names["GuidedTaskPresigner"]}"

  task_flow_name        = "${var.name_prefix}-VMX3_Basic_Task_Flow"
  guided_task_flow_name = "${var.name_prefix}-VMX3_Guided_Task_Flow"
  flow_module_name      = "${var.name_prefix}-VMX3_Main_VM_Module"
  task_view_name        = "${var.name_prefix}-Voicemail Task View"

  # The agent UI hook points at the guided task flow.
  task_flow_content = jsonencode(jsondecode(
    replace(replace(replace(replace(
      file("${path.module}/assets/VMX3_Basic_Task_Flow.json"),
      "__CUSTOMER_QUEUE_FLOW_ARN__", data.aws_connect_contact_flow.customer_queue.arn),
      "__CUSTOMER_REMAINING_FLOW_ARN__", data.aws_connect_contact_flow.customer_remaining.arn),
      "__GUIDED_TASK_FLOW_ARN__", aws_connect_contact_flow.guided_task.arn),
      "\"__GUIDED_TASK_FLOW_NAME__\"", jsonencode(local.guided_task_flow_name)
    )
  ))

  # The view ARN keeps its ":$LATEST" suffix from the export.
  guided_task_flow_content = jsonencode(jsondecode(
    replace(replace(replace(
      file("${path.module}/assets/VMX3_Guided_Task_Flow.json"),
      "__VOICEMAIL_TASK_VIEW_ARN__", awscc_connect_view.task.view_arn),
      "\"displayName\": \"__VOICEMAIL_TASK_VIEW_NAME__\"", "\"displayName\": ${jsonencode(local.task_view_name)}"),
      "__GUIDED_PRESIGNER_ARN__", local.guided_presigner_arn
    )
  ))

  # The queue ARN appears in the vmx3_queue_arn attribute.
  flow_module_content = jsonencode(jsondecode(
    replace(replace(replace(replace(replace(
      file("${path.module}/assets/VMX3_Main_VM_Module.json"),
      "__VOICEMAIL_QUEUE_ARN__", var.voicemail_queue_arn),
      "__VOICEMAIL_BEEP_PROMPT_ARN__", var.beep_prompt_arn),
      "__VOICEMAIL_PROMPT_TABLE_ID__", var.prompt_data_table_id),
      "__VOICEMAIL_TIMESTAMPER_ARN__", local.timestamper_function_arn),
      "\"__VOICEMAIL_PROMPT_TABLE_NAME__\"", jsonencode(var.prompt_data_table_name)
    )
  ))

  task_view = jsondecode(file("${path.module}/assets/Voicemail_Task_View.json"))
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

# Connect invokes the timestamper (flow module) and the guided presigner (guided task flow).
resource "aws_lambda_permission" "connect_timestamper" {
  statement_id   = "AllowConnect-${local.instance_id}"
  action         = "lambda:InvokeFunction"
  function_name  = aws_lambda_function.this["VoicemailTimestamper"].function_name
  principal      = "connect.amazonaws.com"
  source_account = local.account_id
  source_arn     = var.instance_arn
}

resource "aws_connect_lambda_function_association" "timestamper" {
  instance_id  = local.instance_id
  function_arn = aws_lambda_function.this["VoicemailTimestamper"].arn

  depends_on = [aws_lambda_permission.connect_timestamper]
}

resource "aws_lambda_permission" "connect_guided_presigner" {
  statement_id   = "AllowConnect-${local.instance_id}"
  action         = "lambda:InvokeFunction"
  function_name  = aws_lambda_function.this["GuidedTaskPresigner"].function_name
  principal      = "connect.amazonaws.com"
  source_account = local.account_id
  source_arn     = var.instance_arn
}

resource "aws_connect_lambda_function_association" "guided_presigner" {
  instance_id  = local.instance_id
  function_arn = aws_lambda_function.this["GuidedTaskPresigner"].arn

  depends_on = [aws_lambda_permission.connect_guided_presigner]
}

# Agent workspace view shown by the guided task flow.
resource "awscc_connect_view" "task" {
  instance_arn = var.instance_arn
  name         = local.task_view_name
  description  = "Voicemail guided task view: caller details, recording player and transcript."
  template     = jsonencode(local.task_view.Template)
  # The source view has no actions, but Cloud Control requires a non-empty
  # Actions list (awscc drops []). "Close" is never emitted by this template,
  # and the guided flow's ShowView routes every result to the same step.
  actions = length(local.task_view.Actions) > 0 ? local.task_view.Actions : ["Close"]

  tags = [
    for key, value in merge(var.tags, { Name = local.task_view_name }) : {
      key   = key
      value = value
    }
  ]
}

# Shown in the agent workspace for each voicemail task.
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

  # No depends_on the presigner: the flow passes its ARN as a flow attribute
  # (invoked dynamically), and the Packager -> task flow -> guided
  # flow chain would otherwise form a cycle through aws_lambda_function.this.
}

# Task flow started by the Packager for each voicemail (default_guided_task_flow).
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
      condition     = startswith(var.voicemail_queue_arn, "${var.instance_arn}/queue/")
      error_message = "The voicemail queue must belong to the target Connect instance."
    }
    precondition {
      condition     = startswith(var.beep_prompt_arn, "${var.instance_arn}/prompt/")
      error_message = "The beep prompt must belong to the target Connect instance."
    }
  }

  depends_on = [aws_connect_lambda_function_association.timestamper]
}
