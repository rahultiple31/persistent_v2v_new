variable "prod_us_lambda_vpc_id" {
  description = "VPC ID in the target production AWS account."
  type        = string
  nullable    = false
}

variable "prod_us_lambda_subnet_ids" {
  description = "Production Lambda subnet IDs (app-2-a/b)."
  type        = set(string)
  nullable    = false
}

variable "prod_us_endpoint_subnet_ids" {
  description = "Production subnets for the Lambda interface endpoints (endpoint-a/b)."
  type        = set(string)
  nullable    = false
}

# Stage L01_Network: the three Lambda security groups, the five interface
# endpoints and the DynamoDB gateway endpoint. The Lambdas (L02c, L08v) look
# up core-sg and internet-sg by name (prod_lambda_inputs.tf).
module "lambda_network" {
  source = "../../modules-dev-japac/lambda_network"

  providers = {
    aws = aws.us_east_1
  }

  vpc_id              = var.prod_us_lambda_vpc_id
  lambda_subnet_ids   = var.prod_us_lambda_subnet_ids
  endpoint_subnet_ids = var.prod_us_endpoint_subnet_ids
  common_tags         = local.common_tags
}

output "lambda_endpoint_security_group_id" {
  description = "Production Lambda endpoint security group ID."
  value       = module.lambda_network.endpoint_security_group_id
}

output "lambda_core_security_group_id" {
  description = "Production Lambda core security group ID."
  value       = module.lambda_network.core_security_group_id
}

output "lambda_internet_security_group_id" {
  description = "Production Lambda internet security group ID (SNOW, Nextthink_Handoff)."
  value       = module.lambda_network.internet_security_group_id
}
