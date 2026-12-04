variable "prod_us_prod_network" {
  description = "Production VPC and interface endpoints, with an optional existing Lambda core security group."
  type = object({
    vpc_id                        = optional(string, "vpc-09bc9df5afda11bbb") # abv-vpc-accas-prod-vpc-01
    lambda_core_security_group_id = optional(string)
    endpoint_ids = object({
      secretsmanager = string
      transcribe     = string
      connect        = string
      wisdom         = string
      lambda         = string
    })
  })
  nullable = false
}

variable "prod_us_queue_metrics_kms_key" {
  description = "Existing US production customer-managed KMS key ID, alias, or ARN."
  type        = string
  default     = "alias/IAI"
  nullable    = false
}

locals {
  prod_name_prefix = "BTSGSD-PROD-US"
  prod_tags = merge(local.common_tags, {
    Application = local.prod_name_prefix
    Environment = "prod"
    AWSRegion   = "us-east-1"
    RegionCode  = "us-east-1"
  })
}

moved {
  from = module.v2v_foundation
  to   = module.prod_foundation
}

module "prod_foundation" {
  source = "../../modules-prod/v2v-foundation"

  providers = {
    aws = aws.us_east_1
  }

  name_prefix = local.prod_name_prefix
  tags        = local.prod_tags
  network = merge(var.prod_us_prod_network, {
    lambda_core_security_group_id = local.lambda_core_group_id
  })
  queue_metrics_kms_key = var.prod_us_queue_metrics_kms_key

  depends_on = [terraform_data.prod_us_lambda_network]
}

output "prod_foundation" {
  description = "US production queue metrics, reporting storage, code signing, and networking resources."
  value       = module.prod_foundation.resources
}
