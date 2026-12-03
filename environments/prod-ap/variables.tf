variable "aws_region" {
  description = "Default AWS region for the unaliased provider."
  type        = string
  default     = "ap-southeast-1"
}

variable "prod_ap_account_id" {
  description = "AWS account ID for the prod-ap deployment."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{12}$", var.prod_ap_account_id))
    error_message = "Provide the 12-digit prod-ap AWS account ID."
  }
}

variable "environment" {
  description = "Deployment environment name."
  type        = string
  default     = "prod"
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

  # Preserve the existing APAC Application tag during the move.
  default = "btsgsd-prod-us-east-1"
}
