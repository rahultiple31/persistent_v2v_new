variable "aws_region" {
  description = "Default AWS region for the unaliased provider."
  type        = string
  default     = "us-east-1"

  validation {
    condition     = var.aws_region == "us-east-1"
    error_message = "The prod-us deployment must use us-east-1."
  }
}

variable "prod_us_account_id" {
  description = "AWS account ID for the prod-us deployment."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{12}$", var.prod_us_account_id))
    error_message = "Provide the 12-digit prod-us AWS account ID."
  }
}

variable "environment" {
  description = "Deployment environment name."
  type        = string
  default     = "prod"

  validation {
    condition     = var.environment == "prod"
    error_message = "The prod-us deployment must use the prod environment."
  }
}

variable "project_name" {
  description = "Project prefix used for names and tags."
  type        = string
  default     = "btsgsd"
}

variable "contact_center_alias" {
  description = "Alias prefix for the Amazon Connect production instance."
  type        = string
  default     = "connect"
}

variable "connect_name_suffix" {
  description = "Service tag value passed to the Connect module."
  type        = string
  default     = "connect"
}

variable "common_tags" {
  description = "Additional tags applied to all resources."
  type        = map(string)
  default     = {}
}

variable "connect_admin_user_enabled" {
  description = "Whether to create an initial Amazon Connect administrator user."
  type        = bool
  default     = false
}

variable "connect_admin_first_name" {
  description = "First name for the Amazon Connect administrator user."
  type        = string
  default     = null
}

variable "connect_admin_last_name" {
  description = "Last name for the Amazon Connect administrator user."
  type        = string
  default     = null
}

variable "connect_admin_username" {
  description = "Case-sensitive SAML username; it must match the IdP RoleSessionName."
  type        = string
  default     = null
}

variable "connect_admin_email" {
  description = "Secondary notification email for the SAML administrator."
  type        = string
  default     = null
}

variable "app_name" {
  description = "Application name used for tags."
  type        = string

  # Preserve the existing Application tag for the existing US Connect deployment.
  default = "btsgsd-prod-us-east-1"
}

variable "prod_us_prod_network" {
  description = "Production VPC and interface endpoints, with an optional existing Lambda core security group."
  type = object({
    vpc_id                        = optional(string, "vpc-09bc9df5afda11bbb") # abv-vpc-accas-prod-vpc-01
    lambda_core_security_group_id = optional(string)
    endpoint_ids = object({
      secretsmanager = string
      transcribe     = string
      connect        = string
      wisdom         = string
      lambda         = string
    })
  })
  nullable = false
}

variable "prod_us_queue_metrics_kms_key" {
  description = "Existing US production customer-managed KMS key ID, alias, or ARN."
  type        = string
  default     = "alias/IAI"
  nullable    = false
}
