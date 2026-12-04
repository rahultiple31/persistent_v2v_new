module "connect_queue" {
  count  = 1
  source = "../../modules-prod/connect-queue"

  providers = {
    aws = aws.us_east_1
  }

  instance_alias           = local.prod_instance_alias
  queue_name               = var.prod_us_prod.main_queue_name
  outbound_phone_number_id = var.prod_us_prod.outbound_phone_number_id
  outbound_flow_name       = "Default outbound"

  tags = merge(local.prod_tags, {
    Env = "Prod"
    Org = "btsgsd"
  })
  help_desk_phone_numbers = var.prod_us_prod.help_desk_phone_numbers
  depends_on              = [module.connect_us_east_1]
}

module "connect_resources" {
  count  = 1
  source = "../../modules-prod/connect-resources"

  providers = {
    aws   = aws.us_east_1
    awscc = awscc.us_east_1
  }

  instance_id  = local.prod_instance_id
  instance_arn = local.prod_us_connect_instance_arn

  # Created by the connect deployment group (separate state); supplied by ID.
  connect_queue_queue_id      = module.connect_queue[0].queue_id
  outbound_flow_id            = element(reverse(split("/", var.prod_us_prod.outbound_whisper_flow_arn)), 0)
  quick_connect_flow_id       = module.agent_to_agent_transfer_flow[0].flow_id
  help_desk_quick_connect_ids = values(module.connect_queue[0].quick_connect_ids)

  outbound_caller_id_number_id    = var.prod_us_prod.outbound_phone_number_id
  moh_30sec_prompt_s3_uri         = var.prod_us_prod.moh_prompt_s3_uri
  tags                            = local.prod_tags
  name_prefix                     = "BTSGSD-PROD"
  users                           = var.prod_us_prod.users
  quick_connect_mahendra_username = var.prod_us_prod.quick_connect_usernames.mahendra
  quick_connect_smita_username    = var.prod_us_prod.quick_connect_usernames.smita
  quick_connect_govind_username   = var.prod_us_prod.quick_connect_usernames.govind
  depends_on                      = [terraform_data.prod_connect_dependencies]
}

module "external_vms" {
  count = 1

  source = "../../modules-prod/connect_external_vms"

  providers = {
    aws = aws.us_east_1
  }

  instance_name            = local.prod_instance_alias
  external_vm_name         = "External VMs"
  external_vm_phone_number = var.prod_us_prod.external_voicemail_number
  depends_on               = [module.connect_us_east_1]
}

module "connect_views" {
  count  = 1
  source = "../../modules-prod/connect_views"

  providers = {
    awscc = awscc.us_east_1
  }

  connect_instance_arn = local.prod_us_connect_instance_arn
  view_name            = "BTSGSD-PROD-US-Customer Details"
  view_template        = file("${path.module}/metadata/views/customer_details.json")
  common_tags          = local.prod_tags
}

module "abbvie_views" {
  count  = 1
  source = "../../modules-prod/abbvie_views"

  providers = {
    aws = aws.us_east_1
  }

  connect_instance_arn          = local.prod_us_connect_instance_arn
  customer_details_view_arn     = module.connect_views[0].view_latest_arn
  customer_information_view_arn = "${awscc_connect_view.customer_information[0].view_arn}:$LATEST"

  common_tags      = local.prod_tags
  views_lambda_arn = module.views_lambda[0].function_arn
}

module "aiagent_survey_flow" {
  count  = 1
  source = "../../modules-prod/aiagent_survey_flow"

  providers = {
    aws      = aws.us_east_1
    external = external
  }

  settings = merge(local.connect_flow_settings, {
    survey_data_table_id     = local.prod_survey_table_id
    timestamper_lambda_arn   = module.voicemail[0].timestamper_lambda_arn
    voicemail_flow_module_id = module.voicemail[0].flow_module.id
    yesno_bot_alias_arn      = module.lex_yesno_bot[0].connect_bot_alias_arn
  })
}

module "agent_to_agent_transfer_flow" {
  count  = 1
  source = "../../modules-prod/agent_to_agent_transfer_flow"

  providers = {
    aws      = aws.us_east_1
    external = external
  }

  settings = merge(local.imported_flow_settings, {
    transfer_customer_queue_flow_arn = var.prod_us_prod.transfer_customer_queue_flow_arn
  })

  depends_on = [terraform_data.prod_connect_dependencies]
}

module "outbound_whisper_flow" {
  count  = 1
  source = "../../modules-prod/outbound_whisper_flow"

  providers = {
    aws      = aws.us_east_1
    external = external
  }

  settings = local.imported_flow_settings
}

module "customer_queue_flow" {
  count  = 1
  source = "../../modules-prod/customer_queue_flow"

  providers = {
    aws      = aws.us_east_1
    external = external
  }

  settings = merge(local.imported_flow_settings, {
    survey_data_table_id     = local.prod_survey_table_id
    queue_metrics_lambda_arn = aws_connect_lambda_function_association.queue_metrics[0].function_arn
  })
  depends_on = [module.connect_resources, module.lex_customer_queue_flow_bot, module.lex_yesno_bot, module.voicemail]
}

module "btsgsd-Main-IB-Flow" {
  count  = 1
  source = "../../modules-prod/btsgsd-Main-IB-Flow"

  providers = {
    aws = aws.us_east_1
  }

  instance_arn          = local.prod_us_connect_instance_arn
  expected_instance_arn = local.prod_us_connect_instance_arn

  latam_queue_name           = var.prod_us_prod.latam_queue_name
  phone_lookup_function_name = var.prod_us_prod.phone_lookup_function_name

  flow_dependencies = {
    us_queue_arn            = module.connect_queue[0].queue_arn
    customer_queue_flow_arn = module.customer_queue_flow[0].flow_arn
    survey_flow_arn         = module.aiagent_survey_flow[0].flow_arn
    agent_ui_flow_arn       = module.abbvie_views[0].flow_arn

    language_table_id = module.prod_connect_data_tables["routing"].id

    survey_table_id  = local.prod_survey_table_id
    blocker_table_id = module.prod_connect_data_tables["blocker"].id

    session_attributes_lambda_arn = module.BTSGSD-PROD-US-UpdateSessionAttributes[0].lambda_arn
    silence_guard_lambda_arn      = module.silence_guard-prod[0].function_arn
    queue_metrics_lambda_arn      = module.conversion_of_queue_metrics[0].lambda_arn

    # Use the deployed production assistant, agent version, and IT Support alias.
    ai_assistant_arn         = try(module.btsgsd_support_agent[0].assistant_arn, null)
    ai_agent_version_arn     = try(module.btsgsd_support_agent[0].agent_version_arn, null)
    it_support_bot_alias_arn = local.main_ib_it_support_bot_alias_arn
  }

  tags = local.prod_tags

  depends_on = [
    module.BTSGSD-PROD-US-UpdateSessionAttributes,
    module.silence_guard-prod,
    module.connect_resources,
    aws_connect_lambda_function_association.queue_metrics
  ]
}

resource "aws_lambda_permission" "queue_metrics_connect" {
  count    = 1
  provider = aws.us_east_1

  statement_id  = "connect-${local.prod_instance_id}"
  action        = "lambda:InvokeFunction"
  function_name = module.conversion_of_queue_metrics[0].lambda_name
  principal     = "connect.amazonaws.com"

  source_arn     = local.prod_us_connect_instance_arn
  source_account = split(":", local.prod_us_connect_instance_arn)[4]
}

resource "aws_connect_lambda_function_association" "queue_metrics" {
  count    = 1
  provider = aws.us_east_1

  instance_id  = local.prod_instance_id
  function_arn = module.conversion_of_queue_metrics[0].lambda_arn

  depends_on = [aws_lambda_permission.queue_metrics_connect]
}

resource "awscc_connect_view" "customer_information" {
  count    = 1
  provider = awscc.us_east_1

  name         = "BTSGSD-PROD-US-Customer Information"
  instance_arn = local.prod_us_connect_instance_arn
  description  = "Customer Information View"
  actions      = ["Close"]

  template = jsonencode({
    Head = {
      Title = "Customer Information"
      Configuration = {
        Layout = {
          Columns = [12]
        }
      }
    }

    Body = [
      {
        _id  = "CustomerInformationHeader"
        Type = "Header"
        Props = {
          variant = "h2"
        }
        Content = ["Customer Information"]
      },
      {
        _id  = "CustomerInformationAttributes"
        Type = "AttributeSection"
        Props = {
          Heading = "Caller information"
          Columns = 2
          Items = [
            { Label = "Caller name", Value = "$.CallerName" },
            { Label = "User status", Value = "$.UserStatus" },
            { Label = "User ID", Value = "$.UserId" },
            { Label = "Email", Value = "$.Email" },
            { Label = "UPI", Value = "$.UPI" },
            { Label = "Dialed number", Value = "$.DialedNumber" },
            { Label = "Verification status", Value = "$.VerificationStatus" },
            { Label = "Verified via", Value = "$.VerifiedVia" },
            { Label = "Intent", Value = "$.Intent" },
            {
              Label = "Preferred language"
              Value = "$.Customer_Prefferred_Language"
            }
          ]
        }
        Content = []
      },
      {
        _id  = "CustomerInformationSummaryHeader"
        Type = "Header"
        Props = {
          variant = "h3"
        }
        Content = ["Call summary"]
      },
      {
        _id  = "CustomerInformationSummaryText"
        Type = "TextBox"
        Props = {
          Variant = "p"
        }
        Content = ["$.CallSummary"]
      },
      {
        _id  = "CloseCustomerInformation"
        Type = "Button"
        Props = {
          Variant = "primary"
          Action  = "Close"
        }
        Content = ["Close"]
      }
    ]
  })

  tags = [
    for key, value in local.prod_tags : {
      key   = key
      value = value
    }
  ]
}

resource "terraform_data" "prod_connect_dependencies" {
  lifecycle {
    precondition {
      condition = alltrue([
        for arn in [var.prod_us_prod.outbound_whisper_flow_arn, var.prod_us_prod.transfer_customer_queue_flow_arn] :
        startswith(arn, "${local.prod_us_connect_instance_arn}/contact-flow/") &&
        can(regex("/contact-flow/[0-9a-fA-F-]{36}$", arn))
      ])
      error_message = "The existing outbound whisper and transfer customer queue flows must belong to the prod-us Connect instance."
    }

    precondition {
      condition     = startswith(var.prod_us_prod.voicemail_beep_prompt_arn, "${local.prod_us_connect_instance_arn}/prompt/")
      error_message = "The voicemail Beep prompt must belong to the prod-us Connect instance."
    }
  }
}
