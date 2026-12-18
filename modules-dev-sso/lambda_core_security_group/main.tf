terraform {
  required_version = "<= 1.17.3"
  required_providers {
    aws = {
      source = "hashicorp/aws"
      version = "<= 6.75.0"
    }
  }
}

variable "vpc_id" {
  description = "VPC ID for the Lambda core security group."
  type        = string
}

variable "endpoint_security_group_id" {
  description = "Existing security group ID for the AWS interface endpoints."
  type        = string
}

locals {
  security_group_name = "BTSGSD-DEV-US-LAMBDA-core-sg"
}

resource "aws_security_group" "dev_core" {
  name        = local.security_group_name
  description = "Connect Lambdas - AWS services only"
  vpc_id      = var.vpc_id

  tags = {
    Name = local.security_group_name
  }
}

resource "aws_vpc_security_group_egress_rule" "dev_core_to_endpoints" {
  security_group_id            = aws_security_group.dev_core.id
  referenced_security_group_id = var.endpoint_security_group_id
  description                  = "HTTPS to AWS interface endpoints"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
}

resource "aws_vpc_security_group_egress_rule" "dev_core_to_dynamodb" {
  security_group_id = aws_security_group.dev_core.id
  prefix_list_id    = "pl-02cd2c6b"
  description       = "HTTPS to Amazon DynamoDB"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

resource "aws_vpc_security_group_egress_rule" "dev_core_to_s3" {
  security_group_id = aws_security_group.dev_core.id
  prefix_list_id    = "pl-63a5400a"
  description       = "HTTPS to Amazon S3"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

output "security_group_id" {
  description = "ID of the Lambda core security group."
  value       = aws_security_group.dev_core.id
}
