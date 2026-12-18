terraform {
  required_version = "<= 1.17.3"
  required_providers {
    aws = {
      source = "hashicorp/aws"
      version = "<= 6.75.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = ">= 2.0, <= 2.8.1"
    }
    time = {
      source  = "hashicorp/time"
      version = ">= 0.13, <= 0.14.2"
    }
    awscc = {
      source = "hashicorp/awscc"
      version = "<= 1.112.0"
    }
  }
}

data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

data "aws_partition" "current" {}
