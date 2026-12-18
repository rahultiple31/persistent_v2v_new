# Layer 10: AI agent tools (decision D1, off by default; needs D9).
#   10a agentcore_gateway: gateway BTSGSD-DEV-JAPAC-gateway-quick-start with
#       targets snow-userlookup, snow-interaction, nexthink-handoff (one stack).
#   10b connect_Integrations: Connect MCP integration for the gateway.
#   10c btsgsd_support_agent_tools_access (after 10b): lets the SupportAgent (D2) call the
#       MCP tools UserLookUp, handoff, Interaction.
# The gateway needs a second apply to set gateway_id_audience, and attaching
# the tools to the agent is an update of layer 4 (support_agent_gateway_tools_enabled).
# TODO: "update the input schema of the default tools (complete, escalate,
# retrieve)" is not done: the tool schemas live in
# modules-dev-japac/connect_ai_agent/assets/tools and need the new schema first.

module "agentcore_gateway" {
  count  = var.d1_agentcore_gateway_enabled ? 1 : 0
  source = "../../modules-dev-japac/agentcore_gateway"

  providers = {
    aws = aws.us_east_1
  }

  stack_name             = local.names.gateway_stack
  gateway_name           = local.names.gateway
  role_name              = local.names.gateway_role
  lambda_arn             = data.aws_lambda_function.gateway_target["snow"].arn
  interaction_lambda_arn = data.aws_lambda_function.gateway_target["servicenow_interaction"].arn
  nexthink_lambda_arn    = data.aws_lambda_function.gateway_target["nextthink_handoff"].arn
  # connect_instance_url, or by default the URL of the instance in use
  # (https://<instance alias>.my.connect.aws).
  connect_url         = coalesce(var.connect_instance_url, "https://${local.prod_connect_instance_alias}.my.connect.aws")
  gateway_id_audience = var.agentcore_gateway_id_audience
  common_tags         = local.prod_tags
}

module "connect_Integrations" {
  count  = var.d1_agentcore_gateway_enabled ? 1 : 0
  source = "../../modules-dev-japac/connect_Integrations"

  providers = {
    aws = aws.us_east_1
  }

  stack_name           = local.names.integration_stack
  display_name         = local.names.integration_displayname
  connect_instance_arn = local.prod_instance_arn
  gateway_id           = data.aws_cloudformation_stack.gateway[0].outputs["GatewayId"]
  gateway_url          = data.aws_cloudformation_stack.gateway[0].outputs["GatewayUrl"]
  common_tags          = local.prod_tags
}

data "external" "support_agent_for_tools" {
  count   = var.d1_agentcore_gateway_enabled && var.d2_support_agent_enabled ? 1 : 0
  program = [var.python_executable, abspath("${path.module}/../../scripts/resolve-connect-ai-assistant.py")]
  query = {
    instance_arn = local.prod_instance_arn
    agent_name   = local.names.support_agent
    region       = var.aws_region
  }
}

module "btsgsd_support_agent_tools_access" {
  count  = var.d1_agentcore_gateway_enabled && var.d2_support_agent_enabled ? 1 : 0
  source = "../../modules-dev-japac/support_agent_tools_access"

  providers = {
    aws = aws.us_east_1
  }

  connect_instance_arn = local.prod_instance_arn
  python_executable    = var.python_executable
  gateway_id           = data.aws_cloudformation_stack.gateway[0].outputs["GatewayId"]
  tool_ids = [
    for tool in [
      "${local.prod_name_prefix}-snow-userlookup___UserLookUp___UserLookUp",
      "${local.prod_name_prefix}-nexthink-handoff___handoff",
      "${local.prod_name_prefix}-snow-interaction___Interaction__Interaction",
    ] : "gateway_${data.aws_cloudformation_stack.gateway[0].outputs["GatewayId"]}__${tool}"
  ]
  support_agent = {
    agent_arn            = data.external.support_agent_for_tools[0].result.agent_arn
    agent_version_arn    = data.external.support_agent_for_tools[0].result.agent_version_arn
    connect_instance_arn = local.prod_instance_arn
  }
}
