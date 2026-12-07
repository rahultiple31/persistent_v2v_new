data "aws_vpc" "existing" {
  id = "vpc-09bc9df5afda11bbb"
}

data "aws_subnet" "app_a" {
  id = "subnet-0cd6a5c2ef3db4612"
}

data "aws_subnet" "app_b" {
  id = "subnet-0a4077bafb5cf3e15"
}

locals {
  environment = "prod-test"
  subnet_ids  = [data.aws_subnet.app_a.id, data.aws_subnet.app_b.id]
  common_tags = {
    Environment = local.environment
    Project     = "BTSGSD"
    Region      = "us-east-1"
    ManagedBy   = "Terraform"
  }
}

resource "terraform_data" "network_validation" {
  lifecycle {
    precondition {
      condition = (
        data.aws_subnet.app_a.vpc_id == data.aws_vpc.existing.id &&
        data.aws_subnet.app_b.vpc_id == data.aws_vpc.existing.id
      )
      error_message = "Both subnets must belong to the selected VPC."
    }
  }
}

module "core_security_group" {
  source              = "../../../../modules/security_group"
  security_group_name = "BTSGSD-PROD-TEST-US-core-sg"
  description         = "Production test core security group"
  vpc_id              = data.aws_vpc.existing.id
  ingress_rules       = {}
  egress_rules = {
    https = {
      description = "Allow outbound HTTPS traffic"
      cidr_ipv4   = "0.0.0.0/0"
      ip_protocol = "tcp"
      from_port   = 443
      to_port     = 443
    }
  }
  tags       = local.common_tags
  depends_on = [terraform_data.network_validation]
}
