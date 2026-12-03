
variable "prod_ap_cleanup_legacy_hi_in" {
  description = "Enable guarded DRAFT cleanup for a pre-existing IT Support hi_IN locale."
  type        = bool
  default     = false
}

locals {
  create_lambda_core_group = var.prod_ap_v2v_network.lambda_core_security_group_id == null
  lambda_core_group_id = local.create_lambda_core_group ? (
    aws_security_group.lambda_core[0].id
  ) : var.prod_ap_v2v_network.lambda_core_security_group_id
}

resource "aws_security_group" "lambda_core" {
  count    = local.create_lambda_core_group ? 1 : 0
  provider = aws.ap_southeast_1

  name        = "${local.v2v_name_prefix}-LAMBDA-core-sg"
  description = "Connect Lambdas - AWS services only"
  vpc_id      = var.prod_ap_v2v_network.vpc_id
  tags        = merge(local.v2v_tags, { Name = "${local.v2v_name_prefix}-LAMBDA-core-sg" })
}

resource "aws_vpc_security_group_egress_rule" "lambda_core_endpoints" {
  count    = local.create_lambda_core_group ? 1 : 0
  provider = aws.ap_southeast_1

  security_group_id            = local.lambda_core_group_id
  referenced_security_group_id = module.v2v_foundation.resources.lambda_endpoint_group_id
  description                  = "HTTPS to AWS interface endpoints"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  tags                         = local.v2v_tags
}

data "aws_prefix_list" "lambda_core" {
  for_each = local.create_lambda_core_group ? toset(["dynamodb", "s3"]) : toset([])
  provider = aws.ap_southeast_1

  name = "com.amazonaws.ap-southeast-1.${each.key}"
}

resource "aws_vpc_security_group_egress_rule" "lambda_core_gateway" {
  for_each = data.aws_prefix_list.lambda_core
  provider = aws.ap_southeast_1

  security_group_id = local.lambda_core_group_id
  prefix_list_id    = each.value.id
  description       = "HTTPS to ${each.key}"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  tags              = local.v2v_tags
}

resource "aws_security_group" "lambda_internet" {
  provider = aws.ap_southeast_1

  name        = "${local.v2v_name_prefix}-LAMBDA-internet-sg"
  description = "Lambda HTTPS access to ServiceNow through the central firewall"
  vpc_id      = var.prod_ap_v2v_network.vpc_id
  tags        = merge(local.v2v_tags, { Name = "${local.v2v_name_prefix}-LAMBDA-internet-sg" })
}

resource "aws_vpc_security_group_egress_rule" "lambda_internet_https" {
  provider = aws.ap_southeast_1

  security_group_id = aws_security_group.lambda_internet.id
  cidr_ipv4         = "0.0.0.0/0"
  description       = "HTTPS through the central firewall"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  tags              = local.v2v_tags
}

resource "aws_iam_role_policy_attachment" "snow_lambda_vpc_access_policy" {
  provider = aws.ap_southeast_1

  role       = var.prod_ap_v2v.lambda_role_names.snow
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

resource "terraform_data" "lex_it_support_hi_in_cleanup" {
  count = var.prod_ap_cleanup_legacy_hi_in ? 1 : 0

  triggers_replace = {
    configuration = jsonencode({
      account_id = var.prod_ap_account_id
      region     = "ap-southeast-1"
      bot_id     = module.lex_bot[0].bot_id
      bot_name   = local.it_support_bot.name
      locale_id  = "hi_IN"
    })
    script_hash = filesha256("${path.module}/../../modules-prod/lex_bot/delete_draft_locale.py")
  }

  provisioner "local-exec" {
    interpreter = [var.v2v_runtime_settings.python_executable]
    command     = abspath("${path.module}/../../modules-prod/lex_bot/delete_draft_locale.py")

    environment = {
      LEX_CONFIGURATION = self.triggers_replace.configuration
    }
  }

  depends_on = [module.lex_bot]
}
