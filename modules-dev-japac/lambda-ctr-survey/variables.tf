variable "function_name" {
  type    = string
  default = "BTSGSD-DEV-JAPAC-CTR-Survey"
}

variable "runtime" {
  type    = string
  default = "python3.14"
}

variable "handler" {
  type    = string
  default = "lambda_function_ctr_.lambda_handler"
}

variable "source_file" {
  description = "Absolute source path, or null to use the module's CTR Survey source."
  type        = string
  default     = null
}

variable "architectures" {
  type    = list(string)
  default = ["arm64"]
}

variable "memory_size" {
  type    = number
  default = 2048
}

variable "timeout" {
  type    = number
  default = 900
}

variable "ephemeral_storage_size" {
  type    = number
  default = 4096
}

variable "connect_instance_alias" {
  description = "Existing Amazon Connect instance alias."
  type        = string

}

variable "environment_variables" {
  type = map(string)
  default = {
    S3_BUCKET         = "btsgsd-dev-japac-connect-reporting-bucket"
    BUSINESS_TIMEZONE = "EST"
    S3_PREFIX         = "daily/survey/NORAM"
    LOG_LEVEL         = "INFO"
  }
}

variable "log_retention_days" {
  type    = number
  default = 30
}

variable "scheduler_name" {
  type    = string
  default = "BTSGSD-DEV-JAPAC-ACD-Daily-Export"
}

variable "schedule_expression" {
  type    = string
  default = "cron(0 1 * * ? *)"
}

variable "schedule_timezone" {
  description = "Scheduler timezone, independent of BUSINESS_TIMEZONE."
  type        = string
  default     = "America/Chicago"
}

variable "common_tags" {
  type    = map(string)
  default = {}
}
