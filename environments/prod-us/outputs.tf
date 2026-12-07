output "regional_connect_instances" {
  description = "Amazon Connect deployment outputs by region."

  value = {
    "us-east-1" = {
      region             = "us-east-1"
      instance_id        = module.connect_us_east_1[0].instance_id
      instance_arn       = module.connect_us_east_1[0].instance_arn
      queue_id           = module.connect_us_east_1[0].queue_id
      routing_profile_id = module.connect_us_east_1[0].routing_profile_id
      admin_user_id      = module.connect_us_east_1[0].admin_user_id
    }
  }
}


output "prod_connect" {
  description = "Retained production Connect flows, queues, views, and external voicemail quick connect."
  value = {
    main_inbound_flow_arn     = module.btsgsd-Main-IB-Flow[0].flow_arn
    agent_transfer_flow_arn   = module.agent_to_agent_transfer_flow[0].flow_arn
    outbound_whisper_flow_arn = module.outbound_whisper_flow[0].flow_arn
    customer_queue_flow_arn   = module.customer_queue_flow[0].flow_arn
    survey_flow_arn           = module.aiagent_survey_flow[0].flow_arn
    views_flow_arn            = module.abbvie_views[0].flow_arn
    customer_details_arn      = module.connect_views[0].view_arn
    customer_information_arn  = awscc_connect_view.customer_information[0].view_arn
    main_queue_arn            = module.connect_queue[0].queue_arn
    voicemail_queue_arn       = module.connect_resources[0].voicemail_queue_arn
    queue_ids                 = module.connect_resources[0].queue_ids
    routing_profile_ids       = module.connect_resources[0].routing_profile_ids
    quick_connect_ids         = module.connect_resources[0].quick_connect_ids
    external_voicemail_arn    = module.external_vms[0].external_vm_arn
  }
}

output "prod_lex" {
  description = "Production Lex aliases associated with the target Connect instance."
  value = {
    support_alias_arn        = local.main_ib_it_support_bot_alias_arn
    yesno_alias_arn          = module.lex_yesno_bot[0].connect_bot_alias_arn
    customer_queue_alias_arn = module.lex_customer_queue_flow_bot[0].connect_bot_alias_arn
  }
}

output "prod_ai" {
  description = "Production AI assistant, SupportAgent, and AgentCore integration."
  value = {
    assistant_arn     = local.prod_assistant_arn
    support_agent_arn = module.btsgsd_support_agent[0].agent_arn
    gateway           = module.agentcore_gateway[0].deployment
    integration       = module.connect_Integrations[0].deployment
  }
}

output "prod_application" {
  description = "Production application bucket, logs bucket, settings, and inference Region."
  value = {
    bucket         = module.s3_prod[0].v2v_bucket_name
    log_bucket     = module.s3_prod[0].v2v_log_bucket_name
    parameters     = module.ssm_prod[0].parameter_names
    connect_region = local.frontend_config.connectInstanceRegion
    bedrock_region = local.frontend_config.bedrockRegion
  }
}

output "prod_lambda_functions" {
  description = "Production V2V Lambda invocations and scheduled reporting functions."
  value = merge({
    session_attributes = module.BTSGSD-PROD-US-UpdateSessionAttributes[0].lambda_arn
    silence_guard      = module.silence_guard-prod[0].function_arn
    views              = module.views_lambda[0].function_arn
    queue_metrics      = module.conversion_of_queue_metrics[0].lambda_arn
    queue_callback     = module.lex_queueflow_callback[0].lambda_arn
    lex_yesno          = module.lex_yesno[0].lambda_arn
    snow               = module.BTSGSD-PROD-US-SNOW[0].deployment.FunctionArn
    snow_interaction   = module.BTSGSD-PROD-US-ServiceNow_Interaction[0].deployment.function_arn
    nexthink_handoff   = module.BTSGSD-PROD-US-Nextthink_Handoff[0].deployment.function_arn
    ctr_survey         = module.lambda-ctr-survey[0].function_arn
    ctr_daily_export   = module.lambda-connect-daily-ctr-export[0].function_arn
    ctr_consolidation  = module.lambda-connect-daily-ctr-consolidation[0].function_arn
  }, module.voicemail[0].function_arns)
}

output "prod_lambda_core_security_group_id" {
  description = "ID of the Lambda core security group used in prod-us."
  value       = local.lambda_core_group_id
}
