output "endpoint_security_group_id" {
  description = "Security group ID to associate with the Lambda interface endpoints."
  value       = aws_security_group.endpoint.id
}

output "core_security_group_id" {
  description = "Security group ID of the existing production Lambda core group."
  value       = data.aws_security_group.prod_core.id
}
