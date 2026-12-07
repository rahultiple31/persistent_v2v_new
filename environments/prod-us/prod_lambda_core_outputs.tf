output "prod_lambda_core_security_group_id" {
  description = "ID of the Lambda core security group used in prod-us."
  value       = local.lambda_core_group_id
}
