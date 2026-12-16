# Prod network for the Connect Lambdas (stage L01_Network), built like dev:
#   core-sg      all Lambdas. No inbound. Outbound 443 to endpoint-sg and the
#                S3 and DynamoDB prefix lists.
#   endpoint-sg  the interface endpoints. Inbound 443 from core-sg.
#   internet-sg  SNOW and Nextthink_Handoff only. Outbound 443 to 0.0.0.0/0
#                (VPC route 0/0 -> TGW -> central firewall; the firewall must
#                allow the ServiceNow and Nexthink hosts).
#   Interface endpoints (private DNS) in the endpoint subnets, and a DynamoDB
#   gateway endpoint on the Lambda subnets' route tables. The S3 gateway
#   endpoint belongs to the VPC team and is not managed here.
#
# Rules are separate resources so the two groups can reference each other.
# Terraform removes the default allow-all egress rule from groups it creates.
# Any new Lambda security group must also be added to endpoint-sg inbound, or
# the endpoints drop its traffic.

data "aws_region" "current" {}

data "aws_subnet" "lambda" {
  for_each = var.lambda_subnet_ids
  id       = each.value
}

data "aws_subnet" "endpoint" {
  for_each = var.endpoint_subnet_ids
  id       = each.value
}

# Each prod subnet has its own route table (explicit association).
data "aws_route_table" "lambda" {
  for_each  = var.lambda_subnet_ids
  subnet_id = each.value
}

# AWS-managed prefix list for S3 in this region (pl-63a5400a in us-east-1).
data "aws_prefix_list" "s3" {
  name = "com.amazonaws.${data.aws_region.current.region}.s3"
}

locals {
  core_sg_name     = "${var.name_prefix}-core-sg"
  endpoint_sg_name = "${var.name_prefix}-endpoint-sg"
  internet_sg_name = "${var.name_prefix}-internet-sg"
}

# --- Security groups -------------------------------------------------------

resource "aws_security_group" "core" {
  name        = local.core_sg_name
  description = "Connect Lambdas - AWS services only"
  vpc_id      = var.vpc_id
  tags        = merge(var.common_tags, { Name = local.core_sg_name })

  lifecycle {
    precondition {
      condition = alltrue(concat(
        [for s in data.aws_subnet.lambda : s.vpc_id == var.vpc_id],
        [for s in data.aws_subnet.endpoint : s.vpc_id == var.vpc_id]
      ))
      error_message = "Every Lambda and endpoint subnet must belong to the production VPC."
    }
  }
}

resource "aws_security_group" "endpoint" {
  name        = local.endpoint_sg_name
  description = "Interface endpoints for the Connect Lambdas"
  vpc_id      = var.vpc_id
  tags        = merge(var.common_tags, { Name = local.endpoint_sg_name })
}

resource "aws_security_group" "internet" {
  name        = local.internet_sg_name
  description = "Lambda HTTPS to ServiceNow and Nexthink through the central firewall"
  vpc_id      = var.vpc_id
  tags        = merge(var.common_tags, { Name = local.internet_sg_name })
}

# --- Rules -----------------------------------------------------------------

resource "aws_vpc_security_group_egress_rule" "core_to_endpoints" {
  security_group_id            = aws_security_group.core.id
  referenced_security_group_id = aws_security_group.endpoint.id
  description                  = "HTTPS to AWS interface endpoints"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  tags                         = var.common_tags
}

resource "aws_vpc_security_group_egress_rule" "core_to_s3" {
  security_group_id = aws_security_group.core.id
  prefix_list_id    = data.aws_prefix_list.s3.id
  description       = "HTTPS to Amazon S3"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  tags              = var.common_tags
}

# Prefix list ID taken from the gateway endpoint, so no hard-coded ID.
resource "aws_vpc_security_group_egress_rule" "core_to_dynamodb" {
  security_group_id = aws_security_group.core.id
  prefix_list_id    = aws_vpc_endpoint.dynamodb.prefix_list_id
  description       = "HTTPS to Amazon DynamoDB"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  tags              = var.common_tags
}

resource "aws_vpc_security_group_ingress_rule" "endpoint_from_core" {
  security_group_id            = aws_security_group.endpoint.id
  referenced_security_group_id = aws_security_group.core.id
  description                  = "HTTPS from Connect Lambdas"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  tags                         = var.common_tags
}

resource "aws_vpc_security_group_egress_rule" "internet_https" {
  security_group_id = aws_security_group.internet.id
  description       = "HTTPS through the central firewall"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  tags              = var.common_tags
}

# --- Endpoints -------------------------------------------------------------

# Only one private-DNS endpoint per service can exist in a VPC: V2V must reuse
# these (add its security group to endpoint-sg inbound), not create its own.
resource "aws_vpc_endpoint" "interface" {
  for_each = var.interface_endpoint_services

  vpc_id              = var.vpc_id
  service_name        = "com.amazonaws.${data.aws_region.current.region}.${each.value}"
  vpc_endpoint_type   = "Interface"
  private_dns_enabled = true
  subnet_ids          = sort(tolist(var.endpoint_subnet_ids))
  security_group_ids  = [aws_security_group.endpoint.id]

  tags = merge(var.common_tags, { Name = "${var.name_prefix}-endpoint-${each.key}" })

  # Inbound rule first, so the endpoint accepts Lambda traffic once it exists.
  depends_on = [aws_vpc_security_group_ingress_rule.endpoint_from_core]
}

resource "aws_vpc_endpoint" "dynamodb" {
  vpc_id            = var.vpc_id
  service_name      = "com.amazonaws.${data.aws_region.current.region}.dynamodb"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = sort(distinct([for rt in data.aws_route_table.lambda : rt.id]))

  tags = merge(var.common_tags, { Name = "${var.name_prefix}-endpoint-dynamodb" })
}
