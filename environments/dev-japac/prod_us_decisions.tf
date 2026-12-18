# Decisions D1-D10 from PROD_US_SCOPE.md section 4, plus D11 (Phase 2 review).
# Every flag defaults to OFF
# (false) until the team decides. Turning a flag on later and re-running the
# deploy-all pipeline creates the extra resources; where it would UPDATE an
# existing resource instead, the create-only check stops the run and the change
# must go through prod-us-pipelines.yml (see PHASE2_CHANGES.md).

variable "d1_agentcore_gateway_enabled" {
  description = "D1: AgentCore gateway gateway-quick-start, its targets (nexthink-handoff, snow-interaction, snow-userlookup), the Connect MCP integration and the SupportAgent tool access."
  type        = bool
  default     = false

  validation {
    condition     = !var.d1_agentcore_gateway_enabled || var.d9_snow_nextthink_live
    error_message = "D1 needs the SNOW and Nextthink Lambdas live (set d9_snow_nextthink_live = true first)."
  }
}

variable "d2_support_agent_enabled" {
  description = "D2: AI agent BTSGSD-DEV-JAPAC-SupportAgent and prompt BTSGSD-DEV-JAPAC-SupportAgent-prompt. Main-IB-Flow needs the agent, so it is also skipped while this is off."
  type        = bool
  default     = false
}

variable "d3_latam_vm_routing_profiles_enabled" {
  description = "D3: also create BTSGSD-PROD-LATAM-AGENT-RP and BTSGSD-PROD-VM-AGENT-RP (US-AGENT-RP is always created)."
  type        = bool
  default     = false
}

variable "d4_users_enabled" {
  description = "D4: create the Connect users listed in connect_users."
  type        = bool
  default     = false
}

variable "d5_instance_settings_enabled" {
  description = "D5: manage Connect instance settings (Contact Lens, flow logs) on connect_us_east_1. That choice is not in the deploy-all pipeline: apply it with prod-us-pipelines.yml."
  type        = bool
  default     = false
}

variable "d6_quick_connects_enabled" {
  description = "D6: create the phone quick connects in quick_connect_phone_numbers and attach them to the US and LATAM main queues."
  type        = bool
  default     = false
}

variable "d7_outbound_whisper_flow_enabled" {
  description = "D7: create BTSGSD-DEV-JAPAC-OutboundWhisperFlow."
  type        = bool
  default     = false
}

variable "d8_vpc_endpoint_association_enabled" {
  description = "D8: add the Lambda endpoint security group to five EXISTING interface endpoints. Not needed now: stage L01_Network (module lambda_network) creates the endpoints with that group. Leave false."
  type        = bool
  default     = false
}

variable "d9_snow_nextthink_live" {
  description = "D9: the SNOW and Nextthink_Handoff Lambdas are live in prod (\"vpc dependency - Block\"). Off: their alarms are skipped and D1 cannot be enabled."
  type        = bool
  default     = false
}

variable "d10_done_rows_already_in_prod" {
  description = "D10: the \"Done\" rows (yesNo and customerQueueFlowBot bots) already exist in prod. On: those two bots and their log groups are not created; they are only looked up by name."
  type        = bool
  default     = false
}

variable "d11_create_ai_assistant" {
  description = "D11: create the Q in Connect assistant BTSGSD-DEV-JAPAC-ai-domain (no knowledge base) and associate it with the prod instance (stage L04a). Off: an existing assistant must already be associated with the instance (layers 4, 6 and 12c look it up)."
  type        = bool
  default     = false
}
