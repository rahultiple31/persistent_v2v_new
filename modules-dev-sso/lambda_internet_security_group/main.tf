locals {
  security_group_name = "BTSGSD-DEV-US-LAMBDA-internet-sg"
}

resource "aws_security_group" "dev_internet" {
  name        = local.security_group_name
  description = "Lambda HTTPS access to ServiceNow through the central firewall"
  vpc_id      = var.vpc_id

  tags = {
    Name = local.security_group_name
  }
}

# The central firewall restricts HTTPS traffic to the ServiceNow hosts.
resource "aws_vpc_security_group_egress_rule" "dev_internet_https" {
  security_group_id = aws_security_group.dev_internet.id
  description       = "HTTPS through the central firewall"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

# Existing Lambda attachments can use the previous group during the cutover.

removed {
  from = aws_security_group.lambda_internet

  lifecycle {
    destroy = false
  }
}

removed {
  from = aws_vpc_security_group_egress_rule.https_ipv4

  lifecycle {
    destroy = false
  }
}
