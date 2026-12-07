output "security_group_id" {
  description = "ID of the production Lambda core security group."
  value       = aws_security_group.lambda_core.id
}
