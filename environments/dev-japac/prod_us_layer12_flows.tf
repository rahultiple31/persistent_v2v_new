# Layer 12: contact flows.
#   12a abbvie_views (BTSGSD-DEV-JAPAC-Views), aiagent_survey_flow (SurveyFlow),
#       customer_queue_flow (CustomerQueueFlow, 30-second MOH),
#       outbound_whisper_flow (OutboundWhisperFlow, D7)
#   12b agent_to_agent_transfer_flow (AgentToAgentTransferFlow; needs a customer queue flow)
#   12c btsgsd-Main-IB-Flow (last; needs everything above and the SupportAgent, D2)

locals {
  # Display names in the exported flows -> prod names (resolved by
  # connect_flow_resource's plan-time script; read-only AWS CLI calls).
  # The asset is the prod console export (2026-12-10), so the keys are prod
  # names; mapping them to the locals keeps the flow on the names this root uses.
  customer_queue_dependency_names = {
    "BTSGSD-DEV-JAPAC-VMX3_Main_VM_Module"  = local.names.vmx3_flow_module
    "BTSGSD-DEV-JAPAC-PROMPT-DATATABLE"     = "${local.prod_name_prefix}-PROMPT-DATATABLE"
    "BTSGSD-DEV-JAPAC-customerQueueFlowBot" = local.names.customer_queue_bot
    "BTSGSD-DEV-JAPAC-yesNo"                = local.names.yesno_bot
    "BTSGSD-DEV-JAPAC-PROD"                 = var.lex_alias_name
    # Hold music: the export plays MOH_30SEC; prod uses Connect's built-in
    # queue music unless a custom prompt is configured (see the variable).
    "MOH_30SEC" = var.customer_queue_hold_prompt_name
    # Callback branches: queue placeholders in the asset -> prod outbound queues.
    "__LATAM_OUT_QUEUE__" = "BTSGSD-PROD-LATAM-OUT-QUEUE"
    "__US_OUT_QUEUE__"    = "BTSGSD-DEV-JAPAC-OUT-QUEUE"
  }

  flow_settings = {
    instance_arn          = local.prod_instance_arn
    expected_instance_arn = local.prod_instance_arn
    tags                  = local.prod_tags
    python_executable     = var.python_executable
  }
}

# 12a
module "abbvie_views" {
  source = "../../modules-dev-japac/abbvie_views"

  providers = {
    aws = aws.us_east_1
  }

  connect_instance_arn          = local.prod_instance_arn
  customer_details_view_arn     = "${data.external.view["customer_details"].result.view_arn}:$LATEST"
  customer_information_view_arn = "${data.external.view["customer_information"].result.view_arn}:$LATEST"
  views_lambda_arn              = data.aws_lambda_function.views.arn
  common_tags                   = local.prod_tags
}

# 12a
module "aiagent_survey_flow" {
  source = "../../modules-dev-japac/aiagent_survey_flow"

  providers = {
    aws = aws.us_east_1
  }

  settings = merge(local.flow_settings, {
    survey_data_table_id     = local.prompt_table_id
    timestamper_lambda_arn   = data.aws_lambda_function.vm_timestamper.arn
    voicemail_flow_module_id = data.aws_connect_contact_flow_module.vmx3.contact_flow_module_id
    yesno_bot_alias_arn      = data.external.yesno_alias.result.alias_arn
  })
}

# 12a. Hold music: MOH_30SEC in the export is mapped to
# var.customer_queue_hold_prompt_name (default: built-in CustomerQueue.wav).
module "customer_queue_flow" {
  source = "../../modules-dev-japac/customer_queue_flow"

  providers = {
    aws = aws.us_east_1
  }

  settings = merge(local.flow_settings, {
    survey_data_table_id     = local.prompt_table_id
    queue_metrics_lambda_arn = data.aws_lambda_function.queue_metrics.arn
    dependency_names         = local.customer_queue_dependency_names
  })
}

# 12a. D7
module "outbound_whisper_flow" {
  count  = var.d7_outbound_whisper_flow_enabled ? 1 : 0
  source = "../../modules-dev-japac/outbound_whisper_flow"

  providers = {
    aws = aws.us_east_1
  }

  settings = merge(local.flow_settings, {
    tags = merge(local.prod_tags, { Service = var.connect_name_suffix })
  })
}

# 12b. TODO: confirm which customer queue flow it should use (dev uses the
# out-of-scope Transfer-To-Agent-CustomerQueueFlow).
module "agent_to_agent_transfer_flow" {
  source = "../../modules-dev-japac/agent_to_agent_transfer_flow"

  providers = {
    aws = aws.us_east_1
  }

  settings = merge(local.flow_settings, {
    tags                             = merge(local.prod_tags, { Service = var.connect_name_suffix })
    transfer_customer_queue_flow_arn = data.aws_connect_contact_flow.agent_transfer_queue.arn
  })
}

# 12c. Main-IB-Flow goes last. Skipped until D2 (it routes to the SupportAgent).
module "btsgsd-Main-IB-Flow" {
  count  = local.main_ib_enabled ? 1 : 0
  source = "../../modules-dev-japac/btsgsd-Main-IB-Flow"

  providers = {
    aws = aws.us_east_1
  }

  instance_arn          = local.prod_instance_arn
  expected_instance_arn = local.prod_instance_arn

  latam_queue_name           = local.names.latam_main_queue
  phone_lookup_function_name = local.prod_lambda_names.snow

  flow_dependencies = {
    # Dev used the out-of-scope dev main queue and Transfer-To-Agent customer
    # queue flow; prod uses the in-scope US-MAIN queue and CustomerQueueFlow.
    us_queue_arn            = data.aws_connect_queue.us_main[0].arn
    customer_queue_flow_arn = data.aws_connect_contact_flow.customer_queue[0].arn
    survey_flow_arn         = data.aws_connect_contact_flow.survey[0].arn
    agent_ui_flow_arn       = data.aws_connect_contact_flow.views[0].arn

    language_table_id = local.routing_table_id
    survey_table_id   = local.prompt_table_id
    blocker_table_id  = local.blocker_table_id

    session_attributes_lambda_arn = data.aws_lambda_function.session_attributes.arn
    silence_guard_lambda_arn      = data.aws_lambda_function.silence_guard.arn
    queue_metrics_lambda_arn      = data.aws_lambda_function.queue_metrics.arn

    ai_assistant_arn         = data.external.support_agent[0].result.assistant_arn
    ai_agent_version_arn     = data.external.support_agent[0].result.agent_version_arn
    it_support_bot_alias_arn = data.external.it_support_alias[0].result.alias_arn
  }

  tags = local.prod_tags
}
