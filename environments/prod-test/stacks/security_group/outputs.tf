output "security_group_id" {
  value = module.core_security_group.security_group_id
}

output "security_group_name" {
  value = module.core_security_group.security_group_name
}

output "security_group_arn" {
  value = module.core_security_group.security_group_arn
}

output "vpc_id" {
  value = data.aws_vpc.existing.id
}

output "subnet_ids" {
  value = local.subnet_ids
}
