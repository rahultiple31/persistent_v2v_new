output "regional_connect_instances" {
  description = "Amazon Connect instance used by the deployment, by region (the existing instance when connect_instance_arn is set)."

  value = {
    (var.aws_region) = {
      region         = var.aws_region
      instance_id    = data.aws_connect_instance.prod.id
      instance_arn   = data.aws_connect_instance.prod.arn
      instance_alias = data.aws_connect_instance.prod.instance_alias
      existing       = var.connect_instance_arn != null
      # Existing S3 storage (Data storage page) when existing_connect_storage is set.
      storage = var.existing_connect_storage
      # Only set when connect_us_east_1 created the instance.
      queue_id           = try(module.connect_us_east_1[0].queue_id, null)
      routing_profile_id = try(module.connect_us_east_1[0].routing_profile_id, null)
      admin_user_id      = try(module.connect_us_east_1[0].admin_user_id, null)
    }
  }
}

output "connect_phone_numbers" {
  description = "Numbers claimed in the instance by layer 6d (key => E.164 number, ID, ARN, status)."
  value       = try(module.connect_phone_numbers[0].phone_numbers, {})
}

output "japac_lex_yesno_configuration" {
  description = "BTSGSD-DEV-JAPAC-yesNo: alias, version, locales, intents and conversation logs."
  value       = try(module.lex_yesno_bot[0].japac_bot_configuration, null)
}

output "japac_lex_customer_queue_configuration" {
  description = "BTSGSD-DEV-JAPAC-customerQueueFlowBot: alias, version, locales, intents and conversation logs."
  value       = try(module.lex_customer_queue_flow_bot[0].japac_bot_configuration, null)
}

output "japac_lex_locale_map" {
  value = local.japac_lex_locale_map
}
