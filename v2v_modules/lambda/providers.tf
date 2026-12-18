terraform {
  required_version = ">= 1.10.0, <= 1.17.3"

  required_providers {
    archive = {
      source  = "hashicorp/archive"
      version = ">= 2.0, <= 2.8.1"
    }

    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0.0, <= 6.75.0"
    }
  }
}
