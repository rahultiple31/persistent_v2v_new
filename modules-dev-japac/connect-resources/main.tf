locals {
  instance_id  = var.instance_id
  instance_arn = var.instance_arn

  # US queues and the agent routing profile use us_name_prefix
  # (BTSGSD-DEV-JAPAC-MAIN-QUEUE); LATAM ones keep name_prefix.
  us_name_prefix = coalesce(var.us_name_prefix, "${var.name_prefix}-US")

  hours_of_operation_name          = "${var.name_prefix}-HoursOfOperation_EN_ES_PT"
  latam_main_queue_name            = "${var.name_prefix}-LATAM-MAIN-QUEUE"
  latam_out_queue_name             = "${var.name_prefix}-LATAM-OUT-QUEUE"
  us_main_queue_name               = "${local.us_name_prefix}-MAIN-QUEUE"
  us_out_queue_name                = "${local.us_name_prefix}-OUT-QUEUE"
  us_vm_queue_name                 = "${local.us_name_prefix}-VM-QUEUE"
  agent_routing_profile_name       = "${local.us_name_prefix}-AGENT-RP"
  latam_agent_routing_profile_name = "${var.name_prefix}-LATAM-AGENT-RP"
  vm_agent_routing_profile_name    = "${var.name_prefix}-VM-AGENT-RP"

  # awscc resources take tags as a list of key/value objects.
  awscc_tags = [for key, value in var.tags : { key = key, value = value }]
}
