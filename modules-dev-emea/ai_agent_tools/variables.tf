variable "namespace" {
  description = "Registered AgentCore gateway ID."
  type        = string
}

variable "gateway_tool_names" {
  description = "Map of agent-facing tool names to the exact MCP tool names exposed by the gateway."
  type        = map(string)
}
