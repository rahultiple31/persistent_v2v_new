terraform {
  required_version = ">= 1.10.0, <= 1.17.3"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.100.0, <= 6.75.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = ">= 2.0, <= 2.8.1"
    }
    external = {
      source  = "hashicorp/external"
      version = ">= 2.3, <= 2.4.2"
    }
  }
}
