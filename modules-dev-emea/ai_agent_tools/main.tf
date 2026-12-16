locals {
  tool_configurations = [
    for name, gateway_tool_name in var.gateway_tool_names : {
      ToolName = name
      ToolType = "MODEL_CONTEXT_PROTOCOL"
      ToolId   = "gateway_${var.namespace}__${gateway_tool_name}"
    }
  ]
}
