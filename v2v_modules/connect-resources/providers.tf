terraform {
  required_version = "<= 1.17.3"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0, <= 6.75.0"
    }
    # Agent statuses are not supported by hashicorp/aws; awscc (Cloud Control) is used for them.
    awscc = {
      source  = "hashicorp/awscc"
      version = ">= 1.0, <= 1.112.0"
    }
  }
}
