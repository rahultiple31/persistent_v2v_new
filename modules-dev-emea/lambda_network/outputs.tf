output "core_security_group_id" {
  value = aws_security_group.core.id
}

output "endpoint_security_group_id" {
  value = aws_security_group.endpoint.id
}

output "internet_security_group_id" {
  value = aws_security_group.internet.id
}

output "interface_endpoint_ids" {
  value = { for k, e in aws_vpc_endpoint.interface : k => e.id }
}

output "dynamodb_endpoint_id" {
  value = aws_vpc_endpoint.dynamodb.id
}
