locals {
  instance_id = split("/", var.instance_arn)[1]
}

data "aws_connect_queue" "latam" {
  instance_id = local.instance_id
  name        = var.latam_queue_name
}

data "aws_lambda_function" "phone_lookup" {
  function_name = var.phone_lookup_function_name
}

resource "aws_lambda_permission" "phone_lookup" {
  statement_id  = "AllowConnectMainInboundPhoneLookup-${local.instance_id}"
  action        = "lambda:InvokeFunction"
  function_name = data.aws_lambda_function.phone_lookup.function_name
  principal     = "connect.amazonaws.com"

  source_arn     = var.instance_arn
  source_account = split(":", var.instance_arn)[4]
}

resource "aws_connect_lambda_function_association" "phone_lookup" {
  instance_id  = local.instance_id
  function_arn = data.aws_lambda_function.phone_lookup.arn

  depends_on = [aws_lambda_permission.phone_lookup]
}

locals {
  # The asset is the prod console export with every account-specific ID
  # replaced by a ${...} placeholder, filled here. A new export only needs its
  # IDs swapped for the same placeholders; action identifiers may change freely.
  # templatefile fails the plan if the asset names a placeholder not set here.
  main_ib_content = jsonencode(jsondecode(templatefile("${path.module}/assets/BTSGSD-Main-IB-Flow.json", {
    us_queue_arn                  = var.flow_dependencies.us_queue_arn
    latam_queue_arn               = data.aws_connect_queue.latam.arn
    customer_queue_flow_arn       = var.flow_dependencies.customer_queue_flow_arn
    survey_flow_arn               = var.flow_dependencies.survey_flow_arn
    agent_ui_flow_arn             = var.flow_dependencies.agent_ui_flow_arn
    language_table_id             = var.flow_dependencies.language_table_id
    survey_table_id               = var.flow_dependencies.survey_table_id
    blocker_table_id              = var.flow_dependencies.blocker_table_id
    phone_lookup_lambda_arn       = data.aws_lambda_function.phone_lookup.arn
    session_attributes_lambda_arn = var.flow_dependencies.session_attributes_lambda_arn
    silence_guard_lambda_arn      = var.flow_dependencies.silence_guard_lambda_arn
    queue_metrics_lambda_arn      = var.flow_dependencies.queue_metrics_lambda_arn
    # Q in Connect: the V2V assistant, SupportAgent version and IT Support bot.
    ai_assistant_arn         = var.flow_dependencies.ai_assistant_arn
    ai_agent_version_arn     = var.flow_dependencies.ai_agent_version_arn
    it_support_bot_alias_arn = var.flow_dependencies.it_support_bot_alias_arn
  })))

  # Every account and Connect instance ID in the rendered flow must be the
  # target instance's (catches a dev ID left in a new export).
  main_ib_account_id   = split(":", var.instance_arn)[4]
  main_ib_account_ids  = distinct(regexall("arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:([0-9]{12}):", local.main_ib_content)[*][0])
  main_ib_instance_ids = distinct(regexall("instance/([0-9a-f-]{36})", local.main_ib_content)[*][0])
}

resource "aws_connect_contact_flow" "this" {
  instance_id = local.instance_id
  name        = "BTSGSD-DEV-JAPAC-Main-IB-Flow"
  description = "Main inbound flow for the V2V Connect instance."
  type        = "CONTACT_FLOW"
  content     = local.main_ib_content

  tags = merge(var.tags, {
    Name = "BTSGSD-DEV-JAPAC-Main-IB-Flow"
  })

  depends_on = [
    aws_connect_lambda_function_association.phone_lookup
  ]

  lifecycle {
    prevent_destroy = true

    precondition {
      condition     = var.expected_instance_arn == null ? true : var.instance_arn == var.expected_instance_arn
      error_message = "Deploy the main inbound flow only to the selected V2V Connect instance."
    }
    precondition {
      condition     = alltrue([for id in local.main_ib_account_ids : id == local.main_ib_account_id]) && alltrue([for id in local.main_ib_instance_ids : id == local.instance_id])
      error_message = "The rendered flow references another account or Connect instance (${join(", ", concat(local.main_ib_account_ids, local.main_ib_instance_ids))}); replace that ID in the asset with a placeholder."
    }
  }
}
