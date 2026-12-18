terraform {
  required_version = ">= 1.10.0, <= 1.17.3"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.21.0"
    }
  }

  # Reuse the state for the production Lambda core security group.
  backend "s3" {
    bucket       = "terraform-tfstate-production-1-bucket-10232"
    key          = "prod-us/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  alias               = "us_east_1"
  region              = "us-east-1"
  allowed_account_ids = ["142737100710"]
}

# The prod-us endpoint security group looks up this group after bootstrap.
module "prod_lambda_core_security_group" {
  count  = 1
  source = "../../modules-prod/prod_lambda_core_security_group"

  providers = {
    aws = aws.us_east_1
  }

  name   = "BTSGSD-PROD-US-LAMBDA-core-sg"
  vpc_id = "vpc-09bc9df5afda11bbb"
  tags = {
    Project     = "btsgsd"
    Environment = "prod"
    ManagedBy   = "Terraform"
    Platform    = "Amazon Connect"
    Application = "BTSGSD-PROD-US"
    Network     = "Production VPC"
    CostCenter  = "contact-center"
    Owner       = "platform-engineering"
    AWSRegion   = "us-east-1"
    RegionCode  = "us-east-1"
  }
}

moved {
  from = aws_security_group.lambda_core[0]
  to   = module.prod_lambda_core_security_group[0].aws_security_group.lambda_core
}

output "prod_lambda_core_security_group_id" {
  description = "ID of the production Lambda core security group."
  value       = module.prod_lambda_core_security_group[0].security_group_id
}
