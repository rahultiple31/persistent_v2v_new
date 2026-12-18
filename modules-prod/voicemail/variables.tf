variable "name_prefix" {
  description = "Prefix applied to every voicemail resource name."
  type        = string
  default     = "BTSGSD-PROD-US"
  nullable    = false
}

variable "instance_arn" {
  description = "Target (V2V) Amazon Connect instance ARN."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws:connect:[a-z0-9-]+:[0-9]{12}:instance/[0-9a-f-]+$", var.instance_arn))
    error_message = "Provide a valid Amazon Connect instance ARN."
  }
}

variable "voicemail_queue_arn" {
  description = "Voicemail queue ARN in the target instance (VMX3 tasks are routed here)."
  type        = string
  nullable    = false
}

variable "voicemail_queue_name" {
  description = "Display name of the voicemail queue, used only in the flow module metadata."
  type        = string
  default     = "BTSGSD-PROD-US-VM-QUEUE"
}

variable "beep_prompt_arn" {
  description = "Beep.wav prompt ARN in the target instance."
  type        = string
  nullable    = false
}

variable "prompt_data_table_id" {
  description = "Data table ID holding voiceMailSaved and voiceMailModuleError messages by Language."
  type        = string
  nullable    = false
}

variable "prompt_data_table_name" {
  description = "Display name of the prompt data table, used only in the flow module metadata."
  type        = string
  default     = "BTSGSD-PROD-US-PROMPT-DATATABLE"
}

variable "customer_queue_flow_name" {
  description = "Customer queue flow set as the CustomerQueue event hook in the task flow."
  type        = string
  default     = "Default customer queue"
}

variable "customer_remaining_flow_name" {
  description = "Disconnect flow set as the CustomerRemaining event hook in the task flow."
  type        = string
  default     = "Sample disconnect flow"
}


variable "connect_recordings_bucket_name" {
  description = "Bucket where the instance stores call recordings (read by RecordingProcessor)."
  type        = string
  nullable    = false
}

variable "connect_recordings_kms_key_arn" {
  description = "KMS key of the recordings bucket (kms:Decrypt for RecordingProcessor). Null = bucket not KMS-encrypted."
  type        = string
  default     = null
}

variable "associate_ctr_stream" {
  description = "Stream the instance's contact trace records to the new Kinesis stream. Connect allows one CTR stream; remove the existing association first."
  type        = bool
  default     = false
}

variable "associate_agent_events_stream" {
  description = "Stream the instance's agent events to the new Kinesis stream. Connect allows one agent events stream; remove the existing association first."
  type        = bool
  default     = false
}

variable "code_signing_config_arn" {
  description = "Lambda code signing configuration ARN."
  type        = string
  default     = null
}

variable "otel_layer_arn" {
  description = "AWS Distro for OpenTelemetry Python layer used by the existing functions."
  type        = string
}

variable "log_retention_days" {
  description = "CloudWatch log retention for the voicemail functions."
  type        = number
  default     = 30
}

variable "recording_expiration_days" {
  description = "V2VDeletePolicy lifecycle expiration (days), copied from the existing buckets."
  type        = number
  default     = 7
}

variable "packager_settings" {
  description = "VMX3 production Packager environment values for guided-task mode."
  type = object({
    timezone             = optional(string, "America/New_York")
    do_genai_summary     = optional(string, "false")
    inference_model      = optional(string, "AWS::NoValue")
    inference_region     = optional(string, "AWS::NoValue")
    agent_email_key      = optional(string, "Email")
    default_vmx_mode     = optional(string, "guided_task")
    default_email_target = optional(string, "AWS::NoValue")
    default_email_from   = optional(string, "AWS::NoValue")
    agent_email_template = optional(string, "AWS::NoValue")
    queue_email_template = optional(string, "AWS::NoValue")
  })
  default = {}
}

variable "package_version" {
  description = "VMX3 package version reported by the functions."
  type        = string
  default     = "2025.09.13"
}

variable "tags" {
  description = "Tags applied to all resources."
  type        = map(string)
  default     = {}
}
