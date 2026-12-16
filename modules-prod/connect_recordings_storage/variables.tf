variable "instance_id" {
  description = "Connect instance ID."
  type        = string
}

variable "bucket_name" {
  description = "Bucket for call recordings, chat transcripts and scheduled reports."
  type        = string
}

variable "access_logs_bucket_name" {
  description = "Bucket for the recordings bucket's S3 server access logs."
  type        = string
}

variable "storage_resource_types" {
  description = "Connect storage types mapped to the bucket (the console defaults)."
  type        = list(string)
  default     = ["CALL_RECORDINGS", "CHAT_TRANSCRIPTS", "SCHEDULED_REPORTS"]

  validation {
    condition     = alltrue([for t in var.storage_resource_types : contains(["CALL_RECORDINGS", "CHAT_TRANSCRIPTS", "SCHEDULED_REPORTS"], t)])
    error_message = "Supported types: CALL_RECORDINGS, CHAT_TRANSCRIPTS, SCHEDULED_REPORTS."
  }
}

variable "recording_retention_days" {
  description = "Delete recordings/transcripts/reports after this many days. Null = keep (until a retention period is agreed)."
  type        = number
  default     = null
}

variable "noncurrent_version_days" {
  description = "Days to keep overwritten or deleted object versions."
  type        = number
  default     = 90
}

variable "access_log_retention_days" {
  description = "Days to keep S3 server access logs."
  type        = number
  default     = 365
}

variable "tags" {
  type    = map(string)
  default = {}
}
