terraform {
  required_version = ">= 1.10.0, <= 1.17.3"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.21.0"
    }

    awscc = {
      source  = "hashicorp/awscc"
      version = ">= 1.60, <= 1.112.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

provider "awscc" {
  region = "us-east-1"
}
