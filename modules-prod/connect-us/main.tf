locals {
  service_name_prefix          = lower(replace("${var.contact_center_alias}-${var.environment}-${var.region_code}", "_", "-"))
  instance_name                = local.service_name_prefix
  primary_queue_name           = "${local.service_name_prefix}-primary-queue"
  agent_security_profile_name  = "${local.service_name_prefix}-agent-security-profile"
  primary_routing_profile_name = "${local.service_name_prefix}-primary-routing-profile"
  tags = merge(var.common_tags, {
    Name       = local.instance_name
    RegionCode = var.region_code
    AWSRegion  = var.aws_region
    Service    = var.service_name_suffix
  })
}

resource "aws_connect_instance" "this" {
  identity_management_type = "SAML"
  inbound_calls_enabled    = true
  outbound_calls_enabled   = true
  instance_alias           = local.instance_name
  tags                     = local.tags

  # Decision D5 (instance settings). With instance_settings_enabled = false
  # every value is null, so the arguments stay unset exactly as before.
  contact_lens_enabled      = var.instance_settings_enabled ? var.instance_settings.contact_lens_enabled : null
  contact_flow_logs_enabled = var.instance_settings_enabled ? var.instance_settings.contact_flow_logs_enabled : null

  lifecycle {
    precondition {
      condition     = length(local.instance_name) <= 45
      error_message = "Amazon Connect instance aliases must not exceed 45 characters."
    }
  }
}

data "aws_connect_hours_of_operation" "basic" {
  instance_id = aws_connect_instance.this.id
  name        = "Basic Hours"
}

resource "aws_connect_queue" "primary" {
  instance_id           = aws_connect_instance.this.id
  name                  = local.primary_queue_name
  description           = "Primary queue for ${upper(var.region_code)} ${var.environment} contact center."
  hours_of_operation_id = data.aws_connect_hours_of_operation.basic.hours_of_operation_id
  tags                  = merge(local.tags, { Name = local.primary_queue_name })
}

resource "aws_connect_security_profile" "agent" {
  instance_id = aws_connect_instance.this.id
  name        = local.agent_security_profile_name
  permissions = [
    "BasicAgentAccess",
    "OutboundCallAccess"
  ]
  tags = merge(local.tags, { Name = local.agent_security_profile_name })
}

resource "aws_connect_routing_profile" "primary" {
  instance_id               = aws_connect_instance.this.id
  name                      = local.primary_routing_profile_name
  description               = "Primary routing profile for ${upper(var.region_code)} ${var.environment} agents."
  default_outbound_queue_id = aws_connect_queue.primary.queue_id

  queue_configs {
    channel  = "VOICE"
    delay    = 0
    priority = 1
    queue_id = aws_connect_queue.primary.queue_id
  }

  media_concurrencies {
    channel     = "VOICE"
    concurrency = 1
  }

  tags = merge(local.tags, { Name = local.primary_routing_profile_name })
}

data "aws_connect_security_profile" "admin" {
  count       = var.admin_user_enabled ? 1 : 0
  instance_id = aws_connect_instance.this.id
  name        = "Admin"
}

resource "aws_connect_user" "admin" {
  count              = var.admin_user_enabled ? 1 : 0
  instance_id        = aws_connect_instance.this.id
  name               = var.admin_user_username
  routing_profile_id = aws_connect_routing_profile.primary.routing_profile_id

  security_profile_ids = [
    data.aws_connect_security_profile.admin[0].security_profile_id
  ]

  identity_info {
    first_name      = var.admin_user_first_name
    last_name       = var.admin_user_last_name
    secondary_email = var.admin_user_email
  }

  phone_config {
    after_contact_work_time_limit = 0
    phone_type                    = "SOFT_PHONE"
  }

  tags = local.tags
}
