terraform {
  required_version = ">= 1.10.0, <= 1.17.3"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.100.0, <= 6.75.0"
    }
  }
}

variable "connect_instance_arn" {
  description = "Existing V2V Connect instance ARN."
  type        = string
}

variable "python_executable" {
  type    = string
  default = "python3"
}

variable "gateway_id" {
  type = string
}

variable "tool_ids" {
  description = "MCP tool IDs from the SupportAgent tool configuration."
  type        = list(string)
  nullable    = false
}

variable "support_agent" {
  description = "The Terraform-managed SupportAgent (module.btsgsd_support_agent outputs)."
  type = object({
    agent_arn            = string
    agent_version_arn    = string
    connect_instance_arn = string
  })
}

locals {
  grant_script   = abspath("${path.module}/../connect_ai_agent/grant_admin_mcp_tools.py")
  tool_id_prefix = "gateway_${var.gateway_id}__"

  # Strip any :$LATEST qualifier; the version ARN comes from the published version.
  support_agent_arn = trimsuffix(var.support_agent.agent_arn, ":$LATEST")

  access_configuration = {
    connect_instance_arn = var.connect_instance_arn
    aws_profile          = ""
    namespace            = var.gateway_id
    tool_names           = sort([for tool_id in var.tool_ids : trimprefix(tool_id, local.tool_id_prefix)])

    agent_arns = [
      local.support_agent_arn,
      var.support_agent.agent_version_arn,
    ]
  }
}

resource "terraform_data" "admin_mcp_access" {
  input = local.access_configuration

  triggers_replace = {
    configuration = jsonencode(local.access_configuration)
    script_hash   = filesha256(local.grant_script)
    python        = var.python_executable
  }

  provisioner "local-exec" {
    command = "\"${var.python_executable}\" \"${local.grant_script}\""

    environment = {
      SUPPORT_AGENT_ADMIN_ACCESS = jsonencode(self.input)
      AWS_PAGER                  = ""
      AWS_CLI_AUTO_PROMPT        = "off"
    }
  }

  lifecycle {
    precondition {
      condition = length(var.tool_ids) > 0 && alltrue([
        for tool_id in var.tool_ids : startswith(tool_id, local.tool_id_prefix) && tool_id != local.tool_id_prefix
      ])
      error_message = "SupportAgent tool IDs must identify tools in the selected MCP gateway."
    }

    precondition {
      condition     = var.support_agent.connect_instance_arn == var.connect_instance_arn
      error_message = "The SupportAgent must belong to the selected V2V Connect instance."
    }
  }
}
