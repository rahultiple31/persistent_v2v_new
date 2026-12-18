# Outbound whisper flow passed in by ID. The postcondition stops the queues
# from being created or updated if "Default outbound" is wired in from the
# root module. With no flow ID (prod-us: decision D7, deployed after the
# queues) the lookup is skipped and the queues get no outbound whisper flow.
data "aws_connect_contact_flow" "outbound_whisper" {
  count = var.outbound_flow_id != null ? 1 : 0

  instance_id     = local.instance_id
  contact_flow_id = var.outbound_flow_id

  lifecycle {
    postcondition {
      condition     = self.name != "Default outbound"
      error_message = "outbound_flow_id must be the V2V outbound whisper flow (module.connect.outbound_whisper_flow_id), not \"Default outbound\"."
    }
  }
}

locals {
  outbound_flow_id = try(data.aws_connect_contact_flow.outbound_whisper[0].contact_flow_id, null)

  # Outbound caller ID and outbound whisper flow go on the OUT queues only
  # (US-OUT, LATAM-OUT: the default outbound queues of the agent routing
  # profiles). The main and VM queues get no outbound config. The block is
  # written only when there is something to set.
  outbound_caller_configs = var.outbound_caller_id_number_id == null && local.outbound_flow_id == null ? [] : [{
    outbound_caller_id_number_id = var.outbound_caller_id_number_id
    outbound_flow_id             = local.outbound_flow_id
  }]

  # Quick connects attached to the US and LATAM main queues: the phone quick
  # connects (decision D6, quick_connects.tf) plus any help-desk quick connects.
  main_queue_quick_connect_ids = concat(
    local.phone_quick_connect_ids,
    var.help_desk_quick_connect_ids,
  )
}

resource "aws_connect_queue" "latam_main" {
  instance_id           = local.instance_id
  name                  = local.latam_main_queue_name
  description           = local.latam_main_queue_name
  hours_of_operation_id = aws_connect_hours_of_operation.v2v.hours_of_operation_id
  status                = "ENABLED"

  quick_connect_ids = local.main_queue_quick_connect_ids

  tags = merge(var.tags, { Name = local.latam_main_queue_name })
}

resource "aws_connect_queue" "latam_out" {
  instance_id           = local.instance_id
  name                  = local.latam_out_queue_name
  description           = local.latam_out_queue_name
  hours_of_operation_id = aws_connect_hours_of_operation.v2v.hours_of_operation_id
  status                = "ENABLED"

  dynamic "outbound_caller_config" {
    for_each = local.outbound_caller_configs
    content {
      outbound_caller_id_number_id = outbound_caller_config.value.outbound_caller_id_number_id
      outbound_flow_id             = outbound_caller_config.value.outbound_flow_id
    }
  }

  tags = merge(var.tags, { Name = local.latam_out_queue_name })
}

resource "aws_connect_queue" "us_main" {
  instance_id           = local.instance_id
  name                  = local.us_main_queue_name
  description           = local.us_main_queue_name
  hours_of_operation_id = aws_connect_hours_of_operation.v2v.hours_of_operation_id
  status                = "ENABLED"
  quick_connect_ids     = local.main_queue_quick_connect_ids

  tags = merge(var.tags, { Name = local.us_main_queue_name })
}

resource "aws_connect_queue" "us_out" {
  instance_id           = local.instance_id
  name                  = local.us_out_queue_name
  description           = local.us_out_queue_name
  hours_of_operation_id = aws_connect_hours_of_operation.v2v.hours_of_operation_id
  status                = "ENABLED"

  dynamic "outbound_caller_config" {
    for_each = local.outbound_caller_configs
    content {
      outbound_caller_id_number_id = outbound_caller_config.value.outbound_caller_id_number_id
      outbound_flow_id             = outbound_caller_config.value.outbound_flow_id
    }
  }

  tags = merge(var.tags, { Name = local.us_out_queue_name })
}

resource "aws_connect_queue" "us_vm" {
  instance_id           = local.instance_id
  name                  = local.us_vm_queue_name
  description           = local.us_vm_queue_name
  hours_of_operation_id = aws_connect_hours_of_operation.v2v.hours_of_operation_id
  status                = "ENABLED"

  tags = merge(var.tags, { Name = local.us_vm_queue_name })
}
