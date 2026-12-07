# Provide these values in the production tfvars before planning.
# Use production resource identifiers and Secrets Manager secret names.
variable "prod_lambda" {
  description = "Production settings and existing AWS dependencies for the Lambda modules."
  nullable    = false

  type = object({
    code_signing_config_arn       = string
    otel_layer_arn                = string
    ai_agent_source_arn           = string
    assistant_id                  = string
    additional_security_group_ids = optional(list(string), [])
    python_executable             = optional(string, "python3")

    role_names = object({
      snow          = string
      nexthink      = string
      warmup        = string
      queue_metrics = string
      lex_yesno     = string
      lex_callback  = string
    })

    servicenow = object({
      instance                         = string
      secret_name                      = string
      snow_reserved_concurrency        = optional(number)
      interaction_reserved_concurrency = optional(number)
    })

    nexthink = object({
      secret_name          = string
      secret_kms_key_arn   = optional(string)
      reserved_concurrency = optional(number)
      environment          = optional(map(string), {})
    })

    lex = optional(object({
      yesno_alias_arn    = optional(string)
      callback_alias_arn = optional(string)
    }), {})

    queue_metrics = object({
      table_name = string
      table_arn  = string
    })

    reporting = object({
      bucket_name      = string
      kms_key_arn      = string
      expected_regions = optional(list(string), ["NORAM", "EMEA", "JAPAC"])
    })

    voicemail = object({
      queue_arn                     = string
      beep_prompt_arn               = string
      prompt_data_table_id          = string
      prompt_data_table_name        = string
      connect_recordings_bucket     = string
      layer_zip_path                = optional(string, "metadata/layers/vmx3-python-layer.zip")
      associate_ctr_stream          = optional(bool, false)
      associate_agent_events_stream = optional(bool, false)
    })
  })
}
