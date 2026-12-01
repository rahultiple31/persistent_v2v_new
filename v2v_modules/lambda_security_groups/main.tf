# Rules are managed separately to avoid circular group dependencies.
resource "aws_security_group" "endpoint" {
  name        = "BTSGSD-V2V-US-LAMBDA-endpoint-sg"
  description = "Interface endpoints for the Connect Lambdas"
  vpc_id      = var.vpc_id

  tags = merge(var.common_tags, {
    Name = "BTSGSD-V2V-US-LAMBDA-endpoint-sg"
  })
}

# The Dev SSO state manages the core group and its outbound rules.
data "aws_security_group" "dev_core" {
  name   = "BTSGSD-DEV-US-LAMBDA-core-sg"
  vpc_id = var.vpc_id
}

# Endpoint inbound: HTTPS from the Lambda core group.
resource "aws_vpc_security_group_ingress_rule" "endpoint_from_dev_core" {
  security_group_id            = aws_security_group.endpoint.id
  referenced_security_group_id = data.aws_security_group.dev_core.id
  description                  = "HTTPS from Connect Lambdas"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443

  tags = var.common_tags
}

# Release the core group and rules from V2V state for adoption by Dev SSO.
removed {
  from = aws_security_group.dev_core

  lifecycle {
    destroy = false
  }
}

removed {
  from = aws_vpc_security_group_egress_rule.dev_core_to_endpoints

  lifecycle {
    destroy = false
  }
}

removed {
  from = aws_vpc_security_group_egress_rule.dev_core_to_dynamodb

  lifecycle {
    destroy = false
  }
}

removed {
  from = aws_vpc_security_group_egress_rule.dev_core_to_s3

  lifecycle {
    destroy = false
  }
}

# Keep the previous group and its rules available while its consumers move.

removed {
  from = aws_security_group.core

  lifecycle {
    destroy = false
  }
}

removed {
  from = aws_vpc_security_group_ingress_rule.endpoint_from_core

  lifecycle {
    destroy = false
  }
}

removed {
  from = aws_vpc_security_group_egress_rule.core_to_endpoints

  lifecycle {
    destroy = false
  }
}

removed {
  from = aws_vpc_security_group_egress_rule.core_to_s3

  lifecycle {
    destroy = false
  }
}

removed {
  from = aws_vpc_security_group_egress_rule.core_to_dynamodb

  lifecycle {
    destroy = false
  }
}
