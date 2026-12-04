locals {
  create_lambda_core_group = var.prod_us_prod_network.lambda_core_security_group_id == null
  lambda_core_group_id = local.create_lambda_core_group ? (
    aws_security_group.lambda_core[0].id
  ) : var.prod_us_prod_network.lambda_core_security_group_id
}

resource "aws_security_group" "lambda_core" {
  count    = local.create_lambda_core_group ? 1 : 0
  provider = aws.us_east_1

  name        = "${local.prod_name_prefix}-LAMBDA-core-sg"
  description = "Connect Lambdas - AWS services only"
  vpc_id      = var.prod_us_prod_network.vpc_id
  tags        = merge(local.prod_tags, { Name = "${local.prod_name_prefix}-LAMBDA-core-sg" })
}

resource "aws_vpc_security_group_egress_rule" "lambda_core_endpoints" {
  count    = local.create_lambda_core_group ? 1 : 0
  provider = aws.us_east_1

  security_group_id            = local.lambda_core_group_id
  referenced_security_group_id = module.prod_foundation.resources.lambda_endpoint_group_id
  description                  = "HTTPS to AWS interface endpoints"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  tags                         = local.prod_tags
}

data "aws_prefix_list" "lambda_core" {
  for_each = local.create_lambda_core_group ? toset(["dynamodb", "s3"]) : toset([])
  provider = aws.us_east_1

  name = "com.amazonaws.us-east-1.${each.key}"
}

resource "aws_vpc_security_group_egress_rule" "lambda_core_gateway" {
  for_each = data.aws_prefix_list.lambda_core
  provider = aws.us_east_1

  security_group_id = local.lambda_core_group_id
  prefix_list_id    = each.value.id
  description       = "HTTPS to ${each.key}"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  tags              = local.prod_tags
}

resource "aws_security_group" "lambda_internet" {
  provider = aws.us_east_1

  name        = "${local.prod_name_prefix}-LAMBDA-internet-sg"
  description = "Lambda HTTPS access to ServiceNow through the central firewall"
  vpc_id      = var.prod_us_prod_network.vpc_id
  tags        = merge(local.prod_tags, { Name = "${local.prod_name_prefix}-LAMBDA-internet-sg" })
}

resource "aws_vpc_security_group_egress_rule" "lambda_internet_https" {
  provider = aws.us_east_1

  security_group_id = aws_security_group.lambda_internet.id
  cidr_ipv4         = "0.0.0.0/0"
  description       = "HTTPS through the central firewall"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  tags              = local.prod_tags
}

resource "aws_iam_role_policy_attachment" "snow_lambda_vpc_access_policy" {
  provider = aws.us_east_1

  role       = var.prod_us_prod.lambda_role_names.snow
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}


data "aws_subnet" "lambda" {
  for_each = toset(var.prod_us_prod.subnet_ids)
  provider = aws.us_east_1
  id       = each.key
}

data "aws_security_group" "lambda_additional" {
  for_each = toset(var.prod_us_prod.additional_security_group_ids)
  provider = aws.us_east_1
  id       = each.key
}

resource "terraform_data" "prod_us_lambda_network" {
  lifecycle {
    precondition {
      condition = (
        length(data.aws_subnet.lambda) >= 2 &&
        length(toset([for subnet in data.aws_subnet.lambda : subnet.availability_zone])) >= 2 &&
        alltrue([for subnet in data.aws_subnet.lambda : subnet.vpc_id == var.prod_us_prod_network.vpc_id]) &&
        alltrue([for group in data.aws_security_group.lambda_additional : group.vpc_id == var.prod_us_prod_network.vpc_id])
      )
      error_message = "Use subnets in at least two Availability Zones and security groups within the configured prod-us VPC."
    }
  }
}
