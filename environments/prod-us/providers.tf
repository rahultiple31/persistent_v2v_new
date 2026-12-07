terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.21.0"
    }
  }
}

provider "aws" {
  alias               = "us_east_1"
  region              = var.aws_region
  allowed_account_ids = [var.prod_us_account_id]

  default_tags {
    tags = local.common_tags
  }
}
