module "agentcore_gateway" {
  count  = 1
  source = "../../modules-prod/agentcore_gateway"

  providers = {
    aws = aws.us_east_1
  }

  stack_name             = "BTSGSD-PROD-US-AgentCore-DefaultGateway"
  gateway_name           = "BTSGSD-PROD-US-gateway-quick-start"
  role_name              = "BTSGSD-PROD-US-agentcore-default-gateway-role"
  lambda_arn             = module.BTSGSD-PROD-US-SNOW[0].deployment.FunctionArn
  interaction_lambda_arn = module.BTSGSD-PROD-US-ServiceNow_Interaction[0].deployment.function_arn
  nexthink_lambda_arn    = module.BTSGSD-PROD-US-Nextthink_Handoff[0].deployment.function_arn
  connect_url            = var.prod_us_prod.connect_url
  gateway_id_audience    = var.prod_runtime_settings.gateway_id_audience
  common_tags            = local.prod_tags
}

module "connect_Integrations" {
  count = 1

  source = "../../modules-prod/connect_Integrations"

  providers = {
    aws = aws.us_east_1
  }

  stack_name           = "BTSGSD-PROD-US-Connect-SNOW-MCP-Integration"
  display_name         = "BTSGSD-PROD-US-btsgsd_SNOW"
  connect_instance_arn = local.prod_us_connect_instance_arn
  gateway_id           = module.agentcore_gateway[0].deployment.id
  gateway_url          = module.agentcore_gateway[0].deployment.url
  common_tags          = local.prod_tags
}

module "support_agent_tools" {
  count  = 1
  source = "../../modules-prod/ai_agent_tools"

  namespace = module.agentcore_gateway[0].deployment.id

  gateway_tool_names = {
    snow_userlookup_userlookup_userlookup    = module.agentcore_gateway[0].deployment.tool_name
    snow_interaction_interaction_interaction = module.agentcore_gateway[0].deployment.interaction_tool_name
    nexthink_handoff_handoff                 = module.agentcore_gateway[0].deployment.nexthink_tool_name
  }
}

module "btsgsd_support_agent" {
  count  = 1
  source = "../../modules-prod/connect_ai_agent"

  providers = {
    aws   = aws.us_east_1
    awscc = awscc.us_east_1
  }

  # Managed directly through awscc (no CloudFormation stack). Retrieve, Complete
  # and Escalate are copies of the dev btsgsd-SupportAgent tools; Retrieve
  # searches the production knowledge base through a production assistant association.
  agent_name         = "BTSGSD-PROD-US-SupportAgent"
  prompt_name        = "BTSGSD-PROD-US-SupportAgent-prompt"
  source_agent_name  = "SelfServiceOrchestratorVoice"
  source_prompt_name = "SelfServiceOrchestrationVoice"
  prompt_model_id    = var.prod_us_prod.support_prompt_model_id

  assistant_id         = local.prod_assistant_id
  connect_instance_arn = local.prod_us_connect_instance_arn
  knowledge_base_id    = var.prod_us_prod.support_knowledge_base_id
  prompt_yaml_file     = abspath("${path.module}/metadata/prompts/btsgsd-SupportAgent-prompt.yaml")
  python_executable    = var.prod_runtime_settings.python_executable
  tags                 = local.prod_tags
  tool_configurations  = module.support_agent_tools[0].tool_configurations

  depends_on = [
    module.connect_Integrations,
    aws_cloudformation_stack.prod_ai_domain,
  ]
}

module "btsgsd_support_agent_tools_access" {
  count  = 1
  source = "../../modules-prod/support_agent_tools_access"

  providers = {
    aws = aws.us_east_1
  }

  connect_instance_arn = local.prod_us_connect_instance_arn
  python_executable    = var.prod_runtime_settings.python_executable
  gateway_id           = module.agentcore_gateway[0].deployment.id
  tool_ids             = [for tool in module.support_agent_tools[0].tool_configurations : tool.ToolId]
  support_agent = {
    agent_arn            = module.btsgsd_support_agent[0].agent_arn
    agent_version_arn    = module.btsgsd_support_agent[0].agent_version_arn
    connect_instance_arn = module.btsgsd_support_agent[0].deployment.ConnectInstanceArn
  }
}

resource "aws_cloudformation_stack" "prod_ai_domain" {
  count    = 1
  provider = aws.us_east_1
  name     = "${local.prod_name_prefix}-ai-domain"
  tags     = local.prod_tags

  template_body = jsonencode({
    AWSTemplateFormatVersion = "2010-09-09"
    Resources = {
      ProdAssistant = {
        Type = "AWS::Wisdom::Assistant"
        Properties = {
          Name        = "${local.prod_name_prefix}-ai-domain"
          Description = "AI agent domain for the production Amazon Connect instance."
          Type        = "AGENT"
          Tags        = [for key, value in local.prod_tags : { Key = key, Value = value }]
        }
      }
      ProdConnectAssociation = {
        Type = "AWS::Connect::IntegrationAssociation"
        Properties = {
          # CloudFormation requires the instance ARN, not the UUID, here.
          InstanceId      = local.prod_us_connect_instance_arn
          IntegrationType = "WISDOM_ASSISTANT"
          IntegrationArn  = { "Fn::GetAtt" = ["ProdAssistant", "AssistantArn"] }
        }
      }
    }
    Outputs = {
      DomainName = {
        Value = "${local.prod_name_prefix}-ai-domain"
      }
      AssistantId = {
        Value = { Ref = "ProdAssistant" }
      }
      AssistantArn = {
        Value = { "Fn::GetAtt" = ["ProdAssistant", "AssistantArn"] }
      }
      ConnectInstanceArn = {
        Value = local.prod_us_connect_instance_arn
      }
    }
  })
}

data "aws_connect_security_profile" "ai_admin" {
  count       = 1
  provider    = aws.us_east_1
  instance_id = local.prod_instance_id
  name        = "Admin"
}

resource "terraform_data" "prod_ai_admin_security_profiles" {
  count = 1

  input = {
    python_executable = var.prod_runtime_settings.python_executable
    script_path       = abspath("${path.module}/../../modules-prod/connect_ai_agent/assign_admin_security_profile.py")
    config = {
      assistant_id         = local.prod_assistant_id
      connect_instance_arn = local.prod_us_connect_instance_arn
      admin_profile_id     = data.aws_connect_security_profile.ai_admin[0].security_profile_id
      region               = "us-east-1"
    }
  }

  triggers_replace = {
    assistant_id     = local.prod_assistant_id
    admin_profile_id = data.aws_connect_security_profile.ai_admin[0].security_profile_id
    instance_arn     = local.prod_us_connect_instance_arn
    python           = var.prod_runtime_settings.python_executable
    script_hash      = filesha256("${path.module}/../../modules-prod/connect_ai_agent/assign_admin_security_profile.py")
    support_agent    = try(module.btsgsd_support_agent[0].deployment, null)
  }

  provisioner "local-exec" {
    command = "\"${self.input.python_executable}\" \"${self.input.script_path}\""
    environment = {
      AI_AGENT_ADMIN_PROFILE_CONFIG = jsonencode(self.input.config)
    }
  }
}
