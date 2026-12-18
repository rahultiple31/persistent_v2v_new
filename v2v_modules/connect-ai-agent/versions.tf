terraform {
  required_version = ">= 1.10.0, <= 1.17.3"

  required_providers {
    awscc = {
      source  = "hashicorp/awscc"
      version = "~> 1.98.0"
    }

    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.100.0, <= 6.75.0"
    }
  }
}
