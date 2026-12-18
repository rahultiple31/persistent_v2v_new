# Prod copy of v2v_modules/lambda_endpoint_associations (decision D8).
# Adds the existing Lambda endpoint security group to the five existing
# interface endpoints, keeping the groups they already have.
terraform {
  required_version = "<= 1.17.3"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.21.0"
    }
  }
}

variable "vpc_id" {
  description = "Production VPC that holds the interface endpoints."
  type        = string
}

variable "endpoint_security_group_name" {
  description = "Existing security group to add to the five interface endpoints."
  type        = string
  default     = "BTSGSD-PROD-US-LAMBDA-endpoint-sg"
}

variable "endpoint_names" {
  description = "Name tags of the existing interface endpoints, keyed by service. TODO: confirm the prod endpoint Name tags (the dev names are BTSGSD-US-LAMBDA-endpoint-<service>)."
  type        = map(string)
  default = {
    secretsmanager = "BTSGSD-US-LAMBDA-endpoint-secretsmanager"
    transcribe     = "BTSGSD-US-LAMBDA-endpoint-transcribe"
    connect        = "BTSGSD-US-LAMBDA-endpoint-connect"
    wisdom         = "BTSGSD-US-LAMBDA-endpoint-wisdom"
    lambda         = "BTSGSD-US-LAMBDA-endpoint-lambda"
  }
}

data "aws_security_group" "endpoint" {
  name   = var.endpoint_security_group_name
  vpc_id = var.vpc_id
}

# Read existing interface endpoints by their exact Name tags.
data "aws_vpc_endpoint" "this" {
  for_each = var.endpoint_names

  vpc_id = var.vpc_id

  filter {
    name   = "tag:Name"
    values = [each.value]
  }

  filter {
    name   = "vpc-endpoint-type"
    values = ["Interface"]
  }
}

resource "aws_vpc_endpoint_security_group_association" "endpoint" {
  for_each = var.endpoint_names

  vpc_endpoint_id             = data.aws_vpc_endpoint.this[each.key].id
  security_group_id           = data.aws_security_group.endpoint.id
  replace_default_association = false
}

output "endpoint_ids" {
  value = { for service, endpoint in data.aws_vpc_endpoint.this : service => endpoint.id }
}
