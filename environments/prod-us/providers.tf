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
    time = {
      source  = "hashicorp/time"
      version = "~> 0.13"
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

# Same settings without an alias, so a nested module that is not passed a
# provider can never fall back to an unconfigured one.
provider "aws" {
  region              = var.aws_region
  allowed_account_ids = [var.prod_us_account_id]

  default_tags {
    tags = local.common_tags
  }
}

# awscc has no default_tags; modules pass tags explicitly.
provider "awscc" {
  alias  = "us_east_1"
  region = var.aws_region
}

provider "awscc" {
  region = var.aws_region
}

# archive, external and time need no configuration.
