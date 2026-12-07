variable "prod_us_lambda_vpc_id" {
  description = "VPC ID in the target production AWS account."
  type        = string
  nullable    = false
}

variable "prod_us_lambda_subnet_ids" {
  description = "Existing production Lambda subnet IDs."
  type        = set(string)
  nullable    = false
}

module "lambda_security_groups" {
  source = "../../modules-prod/lambda_security_groups"

  providers = {
    aws = aws.us_east_1
  }

  vpc_id      = var.prod_us_lambda_vpc_id
  subnet_ids  = var.prod_us_lambda_subnet_ids
  common_tags = local.common_tags
}

output "lambda_endpoint_security_group_id" {
  description = "Production Lambda endpoint security group ID."
  value       = module.lambda_security_groups.endpoint_security_group_id
}

output "lambda_core_security_group_id" {
  description = "Existing production Lambda core security group ID."
  value       = module.lambda_security_groups.core_security_group_id
}
