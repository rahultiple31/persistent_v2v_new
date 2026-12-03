variable "prod_ap_v2v_network" {
  description = "APAC VPC and interface endpoints, with an optional existing Lambda core security group."
  type = object({
    vpc_id                        = string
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

variable "prod_ap_queue_metrics_kms_key" {
  description = "Existing APAC customer-managed KMS key ID, alias, or ARN."
  type        = string
  default     = "alias/IAI"
  nullable    = false
}

locals {
  v2v_name_prefix = "BTSGSD-PROD-US"
  v2v_tags = merge(local.common_tags, {
    Application = local.v2v_name_prefix
    Environment = "prod"
    AWSRegion   = "ap-southeast-1"
    RegionCode  = "ap-southeast-1"
  })
}

module "v2v_foundation" {
  source = "../../modules-prod/v2v-foundation"

  providers = {
    aws = aws.ap_southeast_1
  }

  name_prefix = local.v2v_name_prefix
  tags        = local.v2v_tags
  network = merge(var.prod_ap_v2v_network, {
    lambda_core_security_group_id = local.lambda_core_group_id
  })
  queue_metrics_kms_key = var.prod_ap_queue_metrics_kms_key
}

output "v2v_foundation" {
  description = "APAC queue metrics, reporting storage, code signing, and networking resources."
  value       = module.v2v_foundation.resources
}
