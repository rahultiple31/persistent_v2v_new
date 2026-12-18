# Layer 4: AI agent (decision D2, off by default).
# BTSGSD-DEV-JAPAC-SupportAgent and BTSGSD-DEV-JAPAC-SupportAgent-prompt on the
# existing prod Q in Connect assistant. There is no knowledge base in prod, so
# the agent is built without one (no Retrieve tool). Bedrock is reached only
# through the AgentCore gateway.

# Gateway MCP tools (UserLookUp, handoff, Interaction). The gateway is created
# later (layer 10, D1), so these are attached on a second pass only.
#
# Layer 4 has its own gateway lookup, read only on that second pass. The shared
# data.aws_cloudformation_stack.gateway is read whenever D1 is on, and layer 4
# runs before layer 10a creates the stack, so using it here failed the plan.
data "aws_cloudformation_stack" "gateway_for_agent_tools" {
  count    = var.d1_agentcore_gateway_enabled && var.support_agent_gateway_tools_enabled ? 1 : 0
  provider = aws.us_east_1
  name     = local.names.gateway_stack
}

module "support_agent_tools" {
  count  = var.d1_agentcore_gateway_enabled && var.support_agent_gateway_tools_enabled ? 1 : 0
  source = "../../modules-dev-japac/ai_agent_tools"

  namespace = data.aws_cloudformation_stack.gateway_for_agent_tools[0].outputs["GatewayId"]

  # Agent-facing tool name => exact gateway tool name (modules-dev-japac/agentcore_gateway).
  # The keys are the names the prompt calls ("Registered tools only: userlookup,
  # interaction, nexthink ... Exact names only"); keep them in step with it.
  gateway_tool_names = {
    userlookup  = "${local.prod_name_prefix}-snow-userlookup___UserLookUp___UserLookUp"
    nexthink    = "${local.prod_name_prefix}-nexthink-handoff___handoff"
    interaction = "${local.prod_name_prefix}-snow-interaction___Interaction__Interaction"
  }
}

module "btsgsd_support_agent" {
  count  = var.d2_support_agent_enabled ? 1 : 0
  source = "../../modules-dev-japac/connect_ai_agent"

  providers = {
    aws   = aws.us_east_1
    awscc = awscc.us_east_1
  }

  agent_name         = local.names.support_agent
  prompt_name        = local.names.support_agent_prompt
  source_agent_name  = "SelfServiceOrchestratorVoice"
  source_prompt_name = "SelfServiceOrchestrationVoice"
  prompt_model_id    = "global.anthropic.claude-sonnet-5"

  assistant_id         = data.external.ai_assistant_for_agent[0].result.assistant_id
  connect_instance_arn = local.prod_instance_arn
  knowledge_base_id    = null
  # AI agent logs: assistant log delivery to /aws/connect/BTSGSD-DEV-JAPAC-ai-agent-logs (L02a).
  log_group_name      = local.names.ai_agent_log_group
  prompt_yaml_file    = abspath("${path.module}/${var.support_agent_prompt_file}")
  python_executable   = var.python_executable
  tags                = local.prod_tags
  tool_configurations = try(module.support_agent_tools[0].tool_configurations, [])

  # BTSGSD-DEV-JAPAC-Guardrails on the prod assistant, created by Terraform with
  # the settings of the console guardrail of 2026-12-10 (that one is deleted
  # in the console before the apply). Its newest version is attached to the agent.
  # Blocked messages: the texts of the earlier V2V guardrail code (commit 0cc33fe);
  # replace them if the team wants other wording.
  guardrail = {
    name                      = local.names.support_agent_guardrail
    blocked_input_messaging   = "I can help with AbbVie Service Desk requests. Please rephrase your request."
    blocked_outputs_messaging = "I cannot provide that response. Please rephrase your support request."
    content_filters = [
      { type = "HATE", input_strength = "LOW", output_strength = "LOW" },
      { type = "INSULTS", input_strength = "LOW", output_strength = "LOW" },
      { type = "SEXUAL", input_strength = "MEDIUM", output_strength = "MEDIUM" },
      { type = "VIOLENCE", input_strength = "MEDIUM", output_strength = "MEDIUM" },
      { type = "MISCONDUCT", input_strength = "LOW", output_strength = "LOW" },
      { type = "PROMPT_ATTACK", input_strength = "MEDIUM", output_strength = "NONE" },
    ]
    managed_word_lists = ["PROFANITY"]
    # Placeholder so the custom-words list is not empty (AWS rejects an empty
    # list next to the profanity filter). A made-up word no caller will say.
    words = ["btsgsdblockplaceholder"]
  }

  # Console "Default AI Agent Configurations": Self Service -> this agent, Latest.
  default_ai_agent = {
    use_case = "Connect.SelfService"
    version  = "$LATEST"
  }
}
