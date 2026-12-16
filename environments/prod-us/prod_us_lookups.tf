# Shared read-only lookups for the prod-us promotion layers.
#
# Every link between layers (pipeline choices / state files) is a lookup by
# name or alias, never a reference to another choice's module: a module
# reference would pull that module into the other state when planning with
# -target. In particular module.connect_us_east_1 CREATES the Connect
# instance and must never be referenced from these layers.
#
# With -target, Terraform reads only the lookups the targeted module uses, so
# a lookup for a later layer never runs while planning an earlier one.

locals {
  prod_name_prefix = "BTSGSD-PROD-US"

  # Same formula as modules-prod/connect-us: btsgsd-prod-us-east-1.
  prod_connect_instance_alias = lower(replace("${var.contact_center_alias}-${var.environment}-us-east-1", "_", "-"))

  prod_instance_arn = data.aws_connect_instance.prod.arn
  prod_instance_id  = data.aws_connect_instance.prod.id
  prod_account_id   = var.prod_us_account_id

  prod_tags = merge(local.common_tags, { Application = local.prod_name_prefix })

  # Existing prod Lambdas (PROD_US_SCOPE.md section 5). Looked up, never created.
  prod_lambda_names = {
    snow                   = "BTSGSD-PROD-US-SNOW"
    silence_guard          = "BTSGSD-PROD-US-silence_guard"
    servicenow_interaction = "BTSGSD-PROD-US-ServiceNow_Interaction"
    lex_yesno              = "BTSGSD-PROD-US-lex-yesNo"
    session_attributes     = "BTSGSD-PROD-US-UpdateSessionAttributes"
    queue_metrics          = "BTSGSD-PROD-US-conversionOfQueueMetrics"
    nextthink_handoff      = "BTSGSD-PROD-US-Nextthink_Handoff"
    lex_queue_callback     = "BTSGSD-PROD-US-lex-QueueFlow-Callback"
    ctr_survey             = "BTSGSD-PROD-US-CTR-Survey"
    ctr_export             = "BTSGSD-PROD-US-connect-daily-ctr-export"
    ctr_consolidation      = "BTSGSD-PROD-US-connect-daily-ctr-consolidation"
    vm_timestamper         = "BTSGSD-PROD-US-voicemail-VoicemailTimestamper"
    vm_recording_processor = "BTSGSD-PROD-US-voicemail-RecordingProcessor"
    vm_transcriber         = "BTSGSD-PROD-US-voicemail-Transcriber"
    vm_transcribe_error    = "BTSGSD-PROD-US-voicemail-TranscribeErrorHandler"
    vm_packager            = "BTSGSD-PROD-US-voicemail-Packager"
    vm_guided_presigner    = "BTSGSD-PROD-US-voicemail-GuidedTaskPresigner"
  }

  # Names created by these layers and looked up by later layers.
  names = {
    reporting_bucket        = "btsgsd-prod-us-connect-reporting-bucket"
    recordings_bucket       = "btsgsd-prod-us-connect-recordings-f7xmf89z"
    recordings_logs_bucket  = "btsgsd-prod-us-connect-recordings-logs-f7xmf89z"
    yesno_bot               = "${local.prod_name_prefix}-yesNo"
    customer_queue_bot      = "${local.prod_name_prefix}-customerQueueFlowBot"
    yesno_log_group         = "/aws/lex/${local.prod_name_prefix}-yesNo"
    customer_queue_log      = "/aws/lex/${local.prod_name_prefix}-customerQueueFlowBot"
    it_support_log_group    = "/aws/lex/${var.it_support_bot.name}"
    ai_agent_log_group      = "/aws/connect/${local.prod_name_prefix}-ai-agent-logs"
    support_agent           = "${local.prod_name_prefix}-SupportAgent"
    support_agent_prompt    = "${local.prod_name_prefix}-SupportAgent-prompt"
    support_agent_guardrail = "${local.prod_name_prefix}-Guardrails"
    us_main_queue           = "BTSGSD-PROD-US-MAIN-QUEUE"
    latam_main_queue        = "BTSGSD-PROD-LATAM-MAIN-QUEUE"
    prompt_table_stack      = "${local.prod_name_prefix}-SurveyDataTable"
    routing_table_stack     = "${local.prod_name_prefix}-BTS-GSD-CustomerNumber"
    customer_number_stack   = "${local.prod_name_prefix}-CustomerNumberDataTable-v3"
    blocker_table_stack     = "${local.prod_name_prefix}-TopLevelBlockerMessage"
    vmx3_flow_module        = "${local.prod_name_prefix}-VMX3_Main_VM_Module"
    customer_details_view   = "${local.prod_name_prefix}-Customer Details"
    customer_info_view      = "${local.prod_name_prefix}-Customer Information"
    customer_queue_flow     = "${local.prod_name_prefix}-CustomerQueueFlow"
    survey_flow             = "${local.prod_name_prefix}-SurveyFlow"
    views_flow              = "${local.prod_name_prefix}-Views"
    gateway_stack           = "${local.prod_name_prefix}-AgentCore-DefaultGateway"
    gateway                 = "${local.prod_name_prefix}-gateway-quick-start"
    gateway_role            = "${local.prod_name_prefix}-agentcore-default-gateway-role"
    integration_stack       = "${local.prod_name_prefix}-Connect-SNOW-MCP-Integration"
    integration_displayname = "${local.prod_name_prefix}-btsgsd_SNOW"
  }

  # Main-IB-Flow routes callers to the SupportAgent, so it waits for D2.
  main_ib_enabled = var.d2_support_agent_enabled

  # Data table IDs from the stacks' DataTableArn output (.../data-table/<id>).
  prompt_table_id  = element(reverse(split("/", data.aws_cloudformation_stack.prompt_table.outputs["DataTableArn"])), 0)
  routing_table_id = try(element(reverse(split("/", data.aws_cloudformation_stack.routing_table[0].outputs["DataTableArn"])), 0), null)
  blocker_table_id = try(element(reverse(split("/", data.aws_cloudformation_stack.blocker_table[0].outputs["DataTableArn"])), 0), null)
}

# NOTE: Terraform reads every lookup a module refers to, even when that
# module's count is 0. Lookups used only by a flagged module therefore carry
# the same flag, so a switched-off layer never fails on a missing resource.

# The prod Connect instance (created by connect_us_east_1, read here by alias).
data "aws_connect_instance" "prod" {
  provider       = aws.us_east_1
  instance_alias = local.prod_connect_instance_alias
}

# Existing prod Lambdas used directly by root wiring. One lookup each, so a
# module only reads the Lambdas it really uses.
data "aws_lambda_function" "lex_yesno" {
  provider      = aws.us_east_1
  function_name = local.prod_lambda_names.lex_yesno
}

data "aws_lambda_function" "lex_queue_callback" {
  provider      = aws.us_east_1
  function_name = local.prod_lambda_names.lex_queue_callback
}

data "aws_lambda_function" "session_attributes" {
  provider      = aws.us_east_1
  function_name = local.prod_lambda_names.session_attributes
}

data "aws_lambda_function" "silence_guard" {
  provider      = aws.us_east_1
  function_name = local.prod_lambda_names.silence_guard
}

data "aws_lambda_function" "queue_metrics" {
  provider      = aws.us_east_1
  function_name = local.prod_lambda_names.queue_metrics
}

data "aws_lambda_function" "vm_timestamper" {
  provider      = aws.us_east_1
  function_name = local.prod_lambda_names.vm_timestamper
}

# SNOW, ServiceNow_Interaction and Nextthink_Handoff back the gateway targets (D1).
data "aws_lambda_function" "gateway_target" {
  for_each      = var.d1_agentcore_gateway_enabled ? toset(["snow", "servicenow_interaction", "nextthink_handoff"]) : toset([])
  provider      = aws.us_east_1
  function_name = local.prod_lambda_names[each.key]
}

data "aws_lambda_function" "views" {
  provider      = aws.us_east_1
  function_name = var.views_lambda_name
}

# The Q in Connect assistant is not created by prod-us; it is found through the
# instance's WISDOM_ASSISTANT integration. TODO: it must exist before layer 6
# (IT Support bot) and layer 4 (SupportAgent, D2).
data "external" "ai_assistant" {
  program = [var.python_executable, abspath("${path.module}/../../scripts/resolve-connect-ai-assistant.py")]
  query = {
    instance_arn = local.prod_instance_arn
    agent_name   = ""
    region       = var.aws_region
  }
}

# Same lookup for the SupportAgent (D2) only.
data "external" "ai_assistant_for_agent" {
  count   = var.d2_support_agent_enabled ? 1 : 0
  program = [var.python_executable, abspath("${path.module}/../../scripts/resolve-connect-ai-assistant.py")]
  query = {
    instance_arn = local.prod_instance_arn
    agent_name   = ""
    region       = var.aws_region
  }
}

# SupportAgent's newest published version, for Main-IB-Flow (layer 12c).
data "external" "support_agent" {
  count   = local.main_ib_enabled ? 1 : 0
  program = [var.python_executable, abspath("${path.module}/../../scripts/resolve-connect-ai-assistant.py")]
  query = {
    instance_arn = local.prod_instance_arn
    agent_name   = local.names.support_agent
    region       = var.aws_region
  }
}

# Lex aliases created in layer 6 (one lookup each).
data "external" "yesno_alias" {
  program = [var.python_executable, abspath("${path.module}/../../scripts/resolve-lex-bot-alias.py")]
  query = {
    bot_name   = local.names.yesno_bot
    alias_name = var.lex_alias_name
    account_id = local.prod_account_id
    region     = var.aws_region
  }
}

data "external" "it_support_alias" {
  count   = local.main_ib_enabled ? 1 : 0
  program = [var.python_executable, abspath("${path.module}/../../scripts/resolve-lex-bot-alias.py")]
  query = {
    bot_name   = var.it_support_bot.name
    alias_name = var.it_support_bot.alias_name
    account_id = local.prod_account_id
    region     = var.aws_region
  }
}

# Reporting bucket and its KMS key (layer 2a), used by iam-ctr and the prompt table template upload.
data "aws_s3_bucket" "reporting" {
  provider = aws.us_east_1
  bucket   = local.names.reporting_bucket
}

data "aws_kms_alias" "reporting" {
  provider = aws.us_east_1
  name     = "alias/${local.names.reporting_bucket}"
}

# Data tables (layer 8), found through their CloudFormation stack output.
data "aws_cloudformation_stack" "prompt_table" {
  provider = aws.us_east_1
  name     = local.names.prompt_table_stack
}

# Used only by Main-IB-Flow ("Load lang config"). The prod flow reads
# BTSGSD-PROD-US-CustomerNumberDataTable (system_phonenumber key), not the
# BTS-GSD-CustomerNumber table (country + system_phonenumber key).
data "aws_cloudformation_stack" "routing_table" {
  count    = local.main_ib_enabled ? 1 : 0
  provider = aws.us_east_1
  name     = local.names.customer_number_stack
}

data "aws_cloudformation_stack" "blocker_table" {
  count    = local.main_ib_enabled ? 1 : 0
  provider = aws.us_east_1
  name     = local.names.blocker_table_stack
}

# Voicemail flow module (layer 9).
data "aws_connect_contact_flow_module" "vmx3" {
  provider    = aws.us_east_1
  instance_id = local.prod_instance_id
  name        = local.names.vmx3_flow_module
}

# Views (layer 11). Both are needed by the same consumer (the Views flow).
data "external" "view" {
  for_each = {
    customer_details     = local.names.customer_details_view
    customer_information = local.names.customer_info_view
  }
  program = [var.python_executable, abspath("${path.module}/../../scripts/resolve-connect-view.py")]
  query = {
    instance_arn = local.prod_instance_arn
    view_name    = each.value
    region       = var.aws_region
  }
}

# Queue (layer 7) and flows (layer 12a) used only by Main-IB-Flow (layer 12c).
data "aws_connect_queue" "us_main" {
  count       = local.main_ib_enabled ? 1 : 0
  provider    = aws.us_east_1
  instance_id = local.prod_instance_id
  name        = local.names.us_main_queue
}

data "aws_connect_contact_flow" "customer_queue" {
  count       = local.main_ib_enabled ? 1 : 0
  provider    = aws.us_east_1
  instance_id = local.prod_instance_id
  name        = local.names.customer_queue_flow
}

data "aws_connect_contact_flow" "survey" {
  count       = local.main_ib_enabled ? 1 : 0
  provider    = aws.us_east_1
  instance_id = local.prod_instance_id
  name        = local.names.survey_flow
}

data "aws_connect_contact_flow" "views" {
  count       = local.main_ib_enabled ? 1 : 0
  provider    = aws.us_east_1
  instance_id = local.prod_instance_id
  name        = local.names.views_flow
}

# Customer queue flow for AgentToAgentTransferFlow (layer 12b).
data "aws_connect_contact_flow" "agent_transfer_queue" {
  provider    = aws.us_east_1
  instance_id = local.prod_instance_id
  name        = var.agent_transfer_customer_queue_flow_name
}

# AgentCore gateway stack (layer 10a, D1).
data "aws_cloudformation_stack" "gateway" {
  count    = var.d1_agentcore_gateway_enabled ? 1 : 0
  provider = aws.us_east_1
  name     = local.names.gateway_stack
}
