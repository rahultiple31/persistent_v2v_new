
variable "prod_us_prod" {
  description = "US production infrastructure references and production contact-center settings."
  type = object({
    connect_url = string
    subnet_ids = optional(list(string), [
      "subnet-0cd6a5c2ef3db4612", # abv-vpc-accas-prod-subnet-app-a
      "subnet-0a4077bafb5cf3e15", # abv-vpc-accas-prod-subnet-app-b
    ])
    additional_security_group_ids    = list(string)
    otel_layer_arn                   = string
    outbound_phone_number_id         = string
    outbound_whisper_flow_arn        = string
    transfer_customer_queue_flow_arn = string
    moh_prompt_s3_uri                = string
    main_queue_name                  = optional(string, "BTSGSD-PROD-US-PROD SSO-US-MAIN-QUEUE")
    latam_queue_name                 = optional(string, "BTSGSD-PROD-LATAM-MAIN-QUEUE")
    phone_lookup_function_name       = string
    help_desk_phone_numbers          = map(string)
    queue_flow_dependency_names      = map(string)
    quick_connect_usernames = object({
      mahendra = string
      smita    = string
      govind   = string
    })
    users = map(object({
      first_name       = string
      last_name        = string
      security_profile = string
      routing_profile  = string
    }))
    lambda_role_names = object({
      snow           = string
      nexthink       = string
      queue_metrics  = string
      queue_callback = string
      yesno          = string
      warmup         = string
    })
    servicenow_instance                     = string
    servicenow_secret_name                  = string
    nexthink_secret_name                    = string
    support_knowledge_base_id               = string
    support_prompt_model_id                 = string
    survey_table_name                       = string
    voicemail_layer_zip_path                = string
    voicemail_beep_prompt_arn               = string
    connect_recordings_bucket               = string
    external_voicemail_number               = string
    associate_voicemail_ctr_stream          = bool
    associate_voicemail_agent_events_stream = bool
    report_source_regions                   = optional(set(string), ["NORAM", "EMEA", "JAPAC"])
    bedrock_region                          = optional(string, "us-east-1")
    cognito_callback_urls                   = list(string)
    cognito_logout_urls                     = list(string)
    monitoring_alert_email_addresses        = list(string)
  })
  nullable = false

  validation {
    condition = alltrue([
      for name in [var.prod_us_prod.servicenow_secret_name, var.prod_us_prod.nexthink_secret_name] :
      length(trimspace(name)) > 0 && !contains([
        "servicenow/stage",
        "servicenow/details",
        "btsgsd-v2v-us-voicemail",
        "btsgsd-prod-us-voicemail",
      ], lower(trimspace(name)))
    ])
    error_message = "Supply existing production ServiceNow and Nexthink secret names."
  }

  validation {
    condition     = can(regex("^arn:aws:lambda:us-east-1:[0-9]{12}:layer:[A-Za-z0-9_-]+:[0-9]+$", var.prod_us_prod.otel_layer_arn))
    error_message = "The OTEL layer must have a versioned Lambda layer ARN in us-east-1."
  }

  validation {
    condition     = var.prod_us_prod.bedrock_region == "us-east-1"
    error_message = "The prod-us Bedrock region must be us-east-1."
  }
}

variable "prod_runtime_settings" {
  description = "Optional production runtime overrides for the existing V2V integrations."
  type = object({
    python_executable                           = optional(string, "python3")
    gateway_id_audience                         = optional(string)
    snow_environment                            = optional(map(string), {})
    snow_reserved_concurrency                   = optional(number)
    servicenow_interaction_environment          = optional(map(string), {})
    servicenow_interaction_reserved_concurrency = optional(number)
    nexthink_environment                        = optional(map(string), {})
    nexthink_reserved_concurrency               = optional(number)
    nexthink_secret_kms_key_arn                 = optional(string)
    sso_enabled                                 = optional(bool, false)
    sso_provider_name                           = optional(string, "EntraID")
    csp_enforced                                = optional(bool, false)
    translation_enabled                         = optional(bool, true)
    prod_dist_path                              = optional(string)
  })
  default = {}
}

locals {
  prod_instance_id     = module.connect_us_east_1[0].instance_id
  prod_instance_alias  = lower(replace("${var.contact_center_alias}-${var.environment}-us-east-1", "_", "-"))
  prod_survey_table_id = element(reverse(split("/", var.prod_us_existing_survey_table_arn)), 0)

  prod_code_signing_arn  = module.prod_foundation.resources.code_signing_config_arn
  prod_reporting_bucket  = module.prod_foundation.resources.reporting_bucket_name
  prod_reporting_kms_arn = module.prod_foundation.resources.reporting_kms_key_arn

  prod_assistant_id     = aws_cloudformation_stack.prod_ai_domain[0].outputs["AssistantId"]
  prod_assistant_arn    = aws_cloudformation_stack.prod_ai_domain[0].outputs["AssistantArn"]
  prod_agent_source_arn = "${replace(local.prod_assistant_arn, ":assistant/", ":ai-agent/")}/*"

  prod_lambda_vpc = {
    subnet_ids = var.prod_us_prod.subnet_ids
    security_group_ids = concat(
      var.prod_us_prod.additional_security_group_ids,
      [local.lambda_core_group_id],
    )
  }

  queue_flow_dependency_name_aliases = {
    "VMX3_Main_VM_Module_abbvie-sd-contactcenter-dev-us" = "VMX3_Main_VM_Module_abbvie-sd-contactcenter-prod-us"
    "VMX3_Main_VM_Module_btsgsd-dev-us-east-1"           = "VMX3_Main_VM_Module_btsgsd-prod-us-east-1"
    "BTSGSD-SSO-US-DEV"                                  = "BTSGSD-SSO-US-PROD"
  }
  queue_flow_dependency_overrides = coalesce(var.prod_us_prod.queue_flow_dependency_names, tomap({}))

  connect_flow_settings = {
    instance_arn          = local.prod_us_connect_instance_arn
    expected_instance_arn = local.prod_us_connect_instance_arn
    tags                  = local.prod_tags
    dependency_names = merge(
      {
        "VMX3_Main_VM_Module_abbvie-sd-contactcenter-prod-us"                                                                             = "${local.prod_name_prefix}-VMX3_Main_VM_Module"
        "VMX3_Main_VM_Module_btsgsd-prod-us-east-1"                                                                                       = "${local.prod_name_prefix}-VMX3_Main_VM_Module"
        "BTSGSD-Survey-DataTable"                                                                                                         = var.prod_us_prod.survey_table_name
        "BTSGSD-SSO-US-customerQueueFlowBot"                                                                                              = "${local.prod_name_prefix}-customerQueueFlowBot"
        "BTSGSD-SSO-US-yesNo"                                                                                                             = "${local.prod_name_prefix}-yesNo"
        "BTSGSD-SSO-US-PROD"                                                                                                              = "${local.prod_name_prefix}-PROD"
        "arn:aws:connect:us-east-1:518902362956:instance/c227a737-3e4f-4c64-8397-2d37e318801d/queue/e9ba99c6-d9ef-4d55-bf3b-430d157f243e" = "BTSGSD-PROD-LATAM-OUT-QUEUE"
        "arn:aws:connect:us-east-1:518902362956:instance/c227a737-3e4f-4c64-8397-2d37e318801d/queue/760ccee0-a0d8-4218-b990-63af0fa85a72" = "${local.prod_name_prefix}-OUT-QUEUE"
      },
      {
        for name, override in local.queue_flow_dependency_overrides :
        local.queue_flow_dependency_name_aliases[name] => override
        if contains(keys(local.queue_flow_dependency_name_aliases), name)
      },
      local.queue_flow_dependency_overrides,
    )
    python_executable = var.prod_runtime_settings.python_executable
  }
  imported_flow_settings = merge(local.connect_flow_settings, {
    tags = merge(local.prod_tags, { Service = var.connect_name_suffix })
  })

  it_support_bot = {
    name       = "${local.prod_name_prefix}-IT-Support_Agent"
    alias_name = "btsgsd-alias-prod-sso"
  }
  main_ib_it_support_bot_alias_arn = data.external.prod_it_support_alias.result.alias_arn

  frontend_config = {
    backendRegion             = "us-east-1"
    identityPoolId            = ""
    userPoolId                = ""
    userPoolWebClientId       = ""
    cognitoDomainURL          = ""
    connectInstanceURL        = var.prod_us_prod.connect_url
    connectInstanceRegion     = "us-east-1"
    transcribeRegion          = "us-east-1"
    translateRegion           = "us-east-1"
    pollyRegion               = "us-east-1"
    bedrockRegion             = var.prod_us_prod.bedrock_region
    novaSonicModelId          = "amazon.nova-2-sonic-v1:0"
    translationEnabled        = tostring(var.prod_runtime_settings.translation_enabled)
    proxyEnabled              = "false"
    ssoProviderName           = var.prod_runtime_settings.sso_enabled ? var.prod_runtime_settings.sso_provider_name : "not-defined"
    refreshTokenValidityHours = "12"
  }

  ssm_parameters = {
    cognitoDomainPrefix   = lower(local.prod_name_prefix)
    cognitoCallbackUrls   = join(",", var.prod_us_prod.cognito_callback_urls)
    cognitoLogoutUrls     = join(",", var.prod_us_prod.cognito_logout_urls)
    connectInstanceURL    = var.prod_us_prod.connect_url
    connectInstanceRegion = local.frontend_config.connectInstanceRegion
    transcribeRegion      = local.frontend_config.transcribeRegion
    translateRegion       = local.frontend_config.translateRegion
    pollyRegion           = local.frontend_config.pollyRegion
    bedrockRegion         = local.frontend_config.bedrockRegion
    novaSonicModelId      = local.frontend_config.novaSonicModelId
    translationEnabled    = local.frontend_config.translationEnabled
    ssoEnabled            = tostring(var.prod_runtime_settings.sso_enabled)
    ssoProviderName       = var.prod_runtime_settings.sso_provider_name
    cspEnforced           = tostring(var.prod_runtime_settings.csp_enforced)
  }
}

data "archive_file" "prod_lambda" {
  for_each = toset(["queue-metrics", "queue-callback", "yesno"])

  type        = "zip"
  source_file = "${path.module}/metadata/${each.key}/lambda_function.py"
  output_path = "${path.module}/metadata/${each.key}/lambda_function.zip"
}

data "aws_security_group" "prod_lambda_core" {
  provider = aws.us_east_1
  id       = local.lambda_core_group_id
}

data "external" "prod_it_support_alias" {
  program = [var.prod_runtime_settings.python_executable, "${path.module}/../../modules-prod/lex_bot/resolve_alias.py"]

  query = {
    bot_id     = module.lex_bot[0].bot_id
    alias_name = local.it_support_bot.alias_name
    account_id = var.prod_us_account_id
    region     = "us-east-1"
  }

  depends_on = [module.lex_bot]
}
