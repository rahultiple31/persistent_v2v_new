terraform {
  required_version = ">= 1.10.0, <= 1.17.3"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0.0, <= 6.75.0"
    }
    external = {
      source  = "hashicorp/external"
      version = ">= 2.3, <= 2.4.2"
    }
  }
}
