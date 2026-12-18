# Layer 4a: Q in Connect assistant ("AI domain") BTSGSD-DEV-JAPAC-ai-domain and
# its WISDOM_ASSISTANT association with the prod instance (D11, default OFF).
# Prod copy of the dev aws_cloudformation_stack.dev_ai_domain, with no
# knowledge base.
#
# Leave D11 off if prod already has an assistant: an instance takes only one
# WISDOM_ASSISTANT association. Either way, layers 4, 6 and 12c find the
# assistant through the instance association (data.external.ai_assistant*),
# so they work with a created or an existing assistant.
module "ai_domain" {
  count  = var.d11_create_ai_assistant ? 1 : 0
  source = "../../modules-dev-japac/ai_domain"

  providers = {
    aws = aws.us_east_1
  }

  name_prefix  = local.prod_name_prefix
  instance_arn = local.prod_instance_arn
  description  = "AI agent domain for the PROD Amazon Connect instance."
  tags = merge(local.prod_tags, {
    Platform             = "Amazon Connect AI Agent"
    AmazonConnectEnabled = "True"
  })
}
