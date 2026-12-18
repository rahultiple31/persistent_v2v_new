# Inputs for the prod-us promotion layers (values in prod-us.auto.tfvars).
# No secrets belong here: secrets stay in Secrets Manager and the pipeline's
# secret variables (AWS_PROD_OIDC_ROLE_ARN).

variable "python_executable" {
  description = "Python used by the plan-time resolvers and apply-time helper scripts (the pipeline agent's python3)."
  type        = string
  default     = "python3"
}

# --- Layer 2 --------------------------------------------------------------
variable "existing_connect_storage" {
  description = <<-EOT
    S3 storage the Connect instance ALREADY uses (console: instance > Data
    storage). Set: connect_recordings_storage associates NO storage with the
    instance (its own buckets and KMS key are kept but unused), and the layers
    use this bucket and key. Null: connect_recordings_storage maps its bucket
    to the instance (new instance only).
      bucket_name   - bucket of Call recordings / Chat transcripts / Exported reports
      kms_key_alias - "Encrypted using this key" (aws/connect -> "alias/aws/connect")
      prefixes      - the per-type prefixes shown on the Data storage page
  EOT
  type = object({
    bucket_name   = string
    kms_key_alias = string
    prefixes = object({
      call_recordings  = string
      chat_transcripts = string
      reports          = string
    })
  })
  default = null

  validation {
    condition     = var.existing_connect_storage == null || startswith(try(var.existing_connect_storage.kms_key_alias, ""), "alias/")
    error_message = "existing_connect_storage.kms_key_alias must start with alias/ (e.g. alias/aws/connect)."
  }
}

variable "queue_info_kms_key_alias" {
  description = "Alias of an existing KMS key for the queueInfo table (dev uses alias/IAI). Null creates a customer managed key for the table (alias/btsgsd-dev-japac-queueinfo)."
  type        = string
  default     = null
}

variable "voicemail_stack_owner" {
  description = <<-EOT
    Who creates the voicemail (VMX3) stack. See OVERLAP.md.
    "lambda_pr" (default): module "voicemail" in the open prod Lambda PR
      (origin/feature_branch, modules-prod/voicemail) creates the buckets, KMS
      keys, Kinesis stream, storage configs, role, layer, EventBridge rules,
      Lambda permissions, event source mapping, flows, flow module and Task
      View with the same names as ours, so voicemail_storage, voicemail_events
      and voicemail_connect create nothing; later layers find the stack by name.
    "promotion": our three modules create it (no Object Lock). Only use this if
      the Lambda PR stops creating those resources, or both sides clash.
  EOT
  type        = string
  default     = "lambda_pr"

  validation {
    condition     = contains(["lambda_pr", "promotion"], var.voicemail_stack_owner)
    error_message = "voicemail_stack_owner must be \"lambda_pr\" or \"promotion\"."
  }
}

variable "voicemail_create_lambda_role" {
  description = "Create BTSGSD-DEV-JAPAC-voicemail-lambdaRole. False looks it up (it is expected to exist with the Lambdas)."
  type        = bool
  default     = false
}

variable "voicemail_create_vmx3_layer" {
  description = "Create BTSGSD-DEV-JAPAC-VMX3-Python-Layer. False looks it up (it is expected to exist with the Lambdas)."
  type        = bool
  default     = false
}

variable "voicemail_connect_recordings_bucket_name" {
  description = "The prod instance's call-recordings bucket. Only needed when voicemail_create_lambda_role is true. TODO."
  type        = string
  default     = null
}

variable "voicemail_associate_ctr_stream" {
  description = "Stream contact trace records to BTSGSD-DEV-JAPAC-voiceMail (dev: true)."
  type        = bool
  default     = true
}

variable "voicemail_associate_agent_events_stream" {
  description = "Stream agent events to BTSGSD-DEV-JAPAC-voiceMail (dev: true)."
  type        = bool
  default     = true
}

# --- Layer 4 / 10 -----------------------------------------------------------
variable "support_agent_prompt_file" {
  description = "SupportAgent prompt YAML, relative to environments/prod-us."
  type        = string
  default     = "metadata/prompts/btsgsd-SupportAgent-prompt.yaml"
}

variable "support_agent_gateway_tools_enabled" {
  description = "Second pass after D1: attach the gateway MCP tools (UserLookUp, handoff, Interaction) to the SupportAgent. This UPDATES the agent, so run it with prod-us-pipelines.yml."
  type        = bool
  default     = false
}

variable "connect_instance_url" {
  description = "Connect instance URL used by the AgentCore gateway (D1). Null: https://<alias of the instance in use>.my.connect.aws. Set it only if the instance uses another domain (e.g. <alias>.awsapps.com/connect)."
  type        = string
  default     = null
}

variable "agentcore_gateway_id_audience" {
  description = "Gateway ID used as the token audience; known only after the first gateway apply (D1 second pass)."
  type        = string
  default     = null
}

# --- Layer 5b ---------------------------------------------------------------
variable "voicemail_create_recording_processor_mapping" {
  description = "Create the Kinesis -> RecordingProcessor mapping. TODO: check whether the Lambda owners already created it."
  type        = bool
  default     = false
}

# --- Layer 6 ----------------------------------------------------------------
variable "lex_alias_name" {
  description = "Alias of the yesNo and customerQueueFlowBot bots (dev: BTSGSD-V2V-US-DEV)."
  type        = string
  default     = "BTSGSD-DEV-JAPAC-PROD"
}

variable "it_support_bot" {
  description = "IT Support Lex bot and its alias (dev: BTSGSD-V2V-US-IT-Support_Agent / btsgsd-alias-dev-sso)."
  type = object({
    name       = string
    alias_name = string
  })
  default = {
    name       = "BTSGSD-DEV-JAPAC-IT-Support_Agent"
    alias_name = "btsgsd-alias-prod-sso"
  }
}

# --- Layer 6d ---------------------------------------------------------------
variable "connect_phone_numbers" {
  description = <<-EOT
    Phone numbers layer 6d (module connect_phone_numbers) claims in the
    instance, by key. AWS picks the actual number (first available for the
    country, type and optional prefix). {} claims none.
      country_code - ISO 3166-1 alpha-2, e.g. GB, NL
      type         - DID (default) or TOLL_FREE
      prefix       - optional E.164 prefix, e.g. +4420
      description  - unique; layer 7 finds the number by it
  EOT
  type = map(object({
    country_code = string
    type         = optional(string, "DID")
    prefix       = optional(string)
    description  = string
  }))
  default = {}
}

# --- Layer 7 ----------------------------------------------------------------
variable "outbound_caller_id_claimed_number" {
  description = "Key in connect_phone_numbers (e.g. \"uk\") whose number is the OUT queues' outbound caller ID. Layer 7 finds it at plan time (scripts/resolve-connect-claimed-phone-number.py). Used only when outbound_caller_id_number_id and outbound_caller_id_phone_number are null."
  type        = string
  default     = null

  validation {
    condition     = var.outbound_caller_id_claimed_number == null || contains(keys(var.connect_phone_numbers), coalesce(var.outbound_caller_id_claimed_number, "-"))
    error_message = "outbound_caller_id_claimed_number must be a key of connect_phone_numbers."
  }
}

variable "outbound_caller_id_number_id" {
  description = "Connect UUID of the claimed prod phone number used as the OUT queues' outbound caller ID. Leave null to resolve it from outbound_caller_id_phone_number."
  type        = string
  default     = null
}

variable "outbound_caller_id_phone_number" {
  description = "E.164 number (e.g. +12124170272) claimed by the prod instance, used as the OUT queues' outbound caller ID. Resolved to its Connect UUID at plan time (scripts/resolve-connect-phone-number.py) unless outbound_caller_id_number_id is set."
  type        = string
  default     = null

  validation {
    condition     = var.outbound_caller_id_phone_number == null || can(regex("^\\+[1-9][0-9]{6,14}$", var.outbound_caller_id_phone_number))
    error_message = "outbound_caller_id_phone_number must be E.164 without spaces or hyphens, e.g. +12124170272."
  }
}

variable "queue_outbound_whisper_flow_name" {
  description = "Outbound whisper flow set on the queues. Null on the first run: the flow (D7, layer 12) is created after the queues, so setting it later is an UPDATE (prod-us-pipelines.yml)."
  type        = string
  default     = null
}

variable "moh_30sec_prompt_s3_uri" {
  description = "Optional S3 URI of a custom 30-second music-on-hold .wav. When set, layer 7 creates the MOH_30SEC prompt; set customer_queue_hold_prompt_name = \"MOH_30SEC\" to use it."
  type        = string
  default     = null
}

variable "customer_queue_hold_prompt_name" {
  description = "Prompt that CustomerQueueFlow plays where the export uses MOH_30SEC. Default: Amazon Connect's built-in queue music, which every instance has, so no custom file is needed. Changing it after the flow exists is an update (run customer_queue_flow through prod-us-pipelines.yml)."
  type        = string
  default     = "CustomerQueue.wav"
}

variable "quick_connect_phone_numbers" {
  description = "D6: phone quick connects, display name => E.164 number. Attached to the US and LATAM main queues."
  type        = map(string)
  default     = {}
}

variable "connect_users" {
  description = "D4: Connect users keyed by SAML username (see modules-dev-japac/connect-resources). TODO."
  type = map(object({
    first_name       = string
    last_name        = string
    security_profile = string
    routing_profile  = string
  }))
  default = {}
}

variable "connect_users_existing" {
  description = "D4: usernames of connect_users that already existed in the instance (created outside Terraform). Layer 7 skips them: they are not created, changed or deleted and keep their own security and routing profiles."
  type        = set(string)
  default     = []

  validation {
    condition     = alltrue([for name in var.connect_users_existing : contains(keys(var.connect_users), name)])
    error_message = "Every connect_users_existing entry must be a username (key) of connect_users."
  }
}

# --- Layer 12 ---------------------------------------------------------------
variable "views_lambda_name" {
  description = "Lambda used by the BTSGSD-DEV-JAPAC-Views flow. It is not one of the 17 Lambdas in scope. TODO: confirm it exists in prod."
  type        = string
  default     = "BTSGSD-DEV-JAPAC-views"
}

variable "agent_transfer_customer_queue_flow_name" {
  description = "Customer queue flow used by AgentToAgentTransferFlow. Dev uses Transfer-To-Agent-CustomerQueueFlow, which is out of scope. TODO: confirm."
  type        = string
  default     = "BTSGSD-DEV-JAPAC-CustomerQueueFlow"
}

# --- Layer 13 ---------------------------------------------------------------
variable "monitoring_alert_email_addresses" {
  description = "Emails subscribed to the alarm topic. TODO: prod on-call addresses."
  type        = list(string)
  default     = []
}
