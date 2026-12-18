data "aws_subnet" "lambda" {
  for_each = var.subnet_ids
  id       = each.value
}

resource "aws_security_group" "endpoint" {
  name        = "BTSGSD-DEV-JAPAC-LAMBDA-endpoint-sg"
  description = "Interface endpoints for the Connect Lambdas"
  vpc_id      = var.vpc_id

  tags = merge(var.common_tags, {
    Name = "BTSGSD-DEV-JAPAC-LAMBDA-endpoint-sg"
  })

  lifecycle {
    precondition {
      condition     = alltrue([for subnet in data.aws_subnet.lambda : subnet.vpc_id == var.vpc_id])
      error_message = "Every Lambda subnet must belong to the production VPC."
    }
  }
}

# The production core security group must already exist in this VPC.
data "aws_security_group" "prod_core" {
  name   = "BTSGSD-DEV-JAPAC-LAMBDA-core-sg"
  vpc_id = var.vpc_id
}

resource "aws_vpc_security_group_ingress_rule" "endpoint_from_prod_core" {
  security_group_id            = aws_security_group.endpoint.id
  referenced_security_group_id = data.aws_security_group.prod_core.id
  description                  = "HTTPS from Connect Lambdas"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443

  tags = var.common_tags
}
