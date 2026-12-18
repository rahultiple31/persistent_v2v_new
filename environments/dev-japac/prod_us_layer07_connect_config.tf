# Layer 7: Connect configuration.
# Queues BTSGSD-DEV-JAPAC-MAIN/OUT/VM-QUEUE and BTSGSD-PROD-LATAM-MAIN/OUT-QUEUE,
# routing profile BTSGSD-DEV-JAPAC-AGENT-RP (D3 adds LATAM/VM), hours of
# operation, agent statuses, security profiles, MOH_30SEC prompt (when its S3
# URI is set), quick connects (D6) and users (D4).
#
# Prompts in general are covered by the prompt data table (layer 8).
# TODO: AI agent permissions for the supervisor/manager security profiles may
# need adding (dev did it with terraform_data.dev_ai_admin_security_profiles).

# Outbound whisper flow for the queues: null on the first run (see the variable).
data "aws_connect_contact_flow" "queue_outbound_whisper" {
  count       = var.queue_outbound_whisper_flow_name != null ? 1 : 0
  provider    = aws.us_east_1
  instance_id = local.prod_instance_id
  name        = var.queue_outbound_whisper_flow_name
}

# Outbound caller ID: resolve the claimed number to its Connect UUID (read-only;
# fails the plan if the number is not claimed by the prod instance).
data "external" "outbound_caller_id_number" {
  count   = var.outbound_caller_id_number_id == null && var.outbound_caller_id_phone_number != null ? 1 : 0
  program = [var.python_executable, abspath("${path.module}/../../scripts/resolve-connect-phone-number.py")]
  query = {
    instance_id  = local.prod_instance_id
    phone_number = var.outbound_caller_id_phone_number
    region       = var.aws_region
  }
}

# Outbound caller ID from a number claimed in layer 6d (connect_phone_numbers),
# found by its country, type and description. Used only when neither
# outbound_caller_id_number_id nor outbound_caller_id_phone_number is set.
data "external" "outbound_caller_id_claimed_number" {
  count   = var.outbound_caller_id_number_id == null && var.outbound_caller_id_phone_number == null && var.outbound_caller_id_claimed_number != null ? 1 : 0
  program = [var.python_executable, abspath("${path.module}/../../scripts/resolve-connect-claimed-phone-number.py")]
  query = {
    instance_id       = local.prod_instance_id
    region            = var.aws_region
    country_code      = local.outbound_caller_id_claim.country_code
    phone_number_type = local.outbound_caller_id_claim.type
    description       = local.outbound_caller_id_claim.description
  }
}

locals {
  # The connect_phone_numbers entry chosen as caller ID (null when none).
  outbound_caller_id_claim = try(var.connect_phone_numbers[var.outbound_caller_id_claimed_number], null)

  outbound_caller_id_number_id = (
    var.outbound_caller_id_number_id != null
    ? var.outbound_caller_id_number_id
    : try(
      data.external.outbound_caller_id_number[0].result.phone_number_id,
      data.external.outbound_caller_id_claimed_number[0].result.phone_number_id,
      null
    )
  )
}

module "connect_resources" {
  source = "../../modules-dev-japac/connect-resources"

  providers = {
    aws   = aws.us_east_1
    awscc = awscc.us_east_1
  }

  instance_id  = local.prod_instance_id
  instance_arn = local.prod_instance_arn
  name_prefix  = "BTSGSD-PROD"
  # US queues/agent RP: BTSGSD-DEV-JAPAC-MAIN/OUT/VM-QUEUE, BTSGSD-DEV-JAPAC-AGENT-RP
  # (the names the flows, voicemail and monitoring look up).
  us_name_prefix = local.prod_name_prefix
  tags           = local.prod_tags

  # Outbound caller ID and whisper flow are set on the OUT queues only.
  outbound_caller_id_number_id = local.outbound_caller_id_number_id
  outbound_flow_id             = try(data.aws_connect_contact_flow.queue_outbound_whisper[0].contact_flow_id, null)

  moh_30sec_prompt_s3_uri = var.moh_30sec_prompt_s3_uri

  # D3
  create_latam_vm_routing_profiles = var.d3_latam_vm_routing_profiles_enabled

  # D6: phone quick connects (service desk numbers), attached to the US and
  # LATAM main queues.
  create_quick_connects = var.d6_quick_connects_enabled
  phone_quick_connects  = var.quick_connect_phone_numbers

  # D4: only the users Terraform creates; connect_users_existing already
  # existed in the instance and are left alone.
  create_users = var.d4_users_enabled
  users = {
    for name, user in var.connect_users : name => user
    if !contains(var.connect_users_existing, name)
  }
}
