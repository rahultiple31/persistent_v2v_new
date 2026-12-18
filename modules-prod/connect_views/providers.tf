terraform {
  required_version = "<= 1.17.3"
  required_providers {
    awscc = {
      source  = "hashicorp/awscc"
      version = ">= 1.0, <= 1.112.0"
    }
  }
}
