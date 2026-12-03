terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.21.0"
    }
    awscc = {
      source  = "hashicorp/awscc"
      version = "~> 1.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.0"
    }
    external = {
      source  = "hashicorp/external"
      version = "~> 2.3"
    }
  }
}

provider "aws" {
  region              = var.aws_region
  allowed_account_ids = [var.prod_ap_account_id]

  default_tags {
    tags = local.common_tags
  }
}

provider "aws" {
  alias               = "ap_southeast_1"
  region              = "ap-southeast-1"
  allowed_account_ids = [var.prod_ap_account_id]

  default_tags {
    tags = local.common_tags
  }
}

provider "awscc" {
  alias  = "ap_southeast_1"
  region = "ap-southeast-1"
}
