# Optional: make this agent the assistant's default for an orchestrator use
# case, like the console's "Default AI Agent Configurations" table
# (prod-us: "Self Service" -> BTSGSD-DEV-JAPAC-SupportAgent, version Latest).
# There is no provider resource for this setting (UpdateAssistantAIAgent), so
# set_default_ai_agent.py applies it. It runs again when the agent or the
# setting changes. Removing it does not reset the default in the console.

variable "default_ai_agent" {
  description = "Optional default AI agent setting on the assistant. use_case e.g. Connect.SelfService; version \"$LATEST\" (the console's Latest) or \"published\" (the version this module publishes). Null = not managed."
  type = object({
    use_case = string
    version  = optional(string, "$LATEST")
  })
  default = null

  validation {
    condition     = var.default_ai_agent == null ? true : contains(["$LATEST", "published"], var.default_ai_agent.version)
    error_message = "default_ai_agent.version must be \"$LATEST\" or \"published\"."
  }
}

locals {
  default_ai_agent_configuration = var.default_ai_agent == null ? null : {
    assistant_id = var.assistant_id
    region       = data.aws_region.current.region
    account_id   = data.aws_caller_identity.current.account_id
    aws_profile  = var.aws_profile
    ai_agent_id  = awscc_wisdom_ai_agent.support.ai_agent_id
    qualifier    = var.default_ai_agent.version == "published" ? local.agent_version_number : "$LATEST"
    use_case     = var.default_ai_agent.use_case
  }
}

resource "terraform_data" "default_ai_agent" {
  count = var.default_ai_agent == null ? 0 : 1

  input = local.default_ai_agent_configuration

  triggers_replace = {
    configuration = jsonencode(local.default_ai_agent_configuration)
    script_hash   = filesha256("${path.module}/set_default_ai_agent.py")
  }

  provisioner "local-exec" {
    command = "\"${var.python_executable}\" \"${abspath("${path.module}/set_default_ai_agent.py")}\""

    environment = {
      DEFAULT_AI_AGENT    = jsonencode(self.input)
      AWS_PAGER           = ""
      AWS_CLI_AUTO_PROMPT = "off"
    }
  }

  # $LATEST follows every agent update; the agent's new version is published
  # first so the console shows the same content as the flows.
  depends_on = [awscc_wisdom_ai_agent_version.support]
}
