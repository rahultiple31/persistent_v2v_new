terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
    }
  }
}

variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "tags" {
  type = map(string)
}

resource "aws_security_group" "lambda_core" {
  name        = var.name
  description = "Connect Lambdas - AWS services only"
  vpc_id      = var.vpc_id
  tags        = merge(var.tags, { Name = var.name })
}
