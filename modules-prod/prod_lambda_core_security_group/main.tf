terraform {
  required_version = "<= 1.17.3"
  required_providers {
    aws = {
      source = "hashicorp/aws"
      version = "<= 6.75.0"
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
