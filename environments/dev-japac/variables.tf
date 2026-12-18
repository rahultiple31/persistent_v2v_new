variable "aws_region" {
  description = "AWS region for the dev-japac Connect deployment: the region of the existing Connect instance."
  type        = string
  default     = "eu-central-1"

  # Connect queues, flows, users, Lex bots, Lambdas and Q in Connect must be in
  # the same region as the instance they are attached to.
  validation {
    condition     = var.aws_region == "eu-central-1"
    error_message = "The dev-japac deployment must use eu-central-1 (the region of the existing Connect instance)."
  }
}

variable "connect_instance_arn" {
  description = "ARN of the EXISTING Amazon Connect instance every dev-japac resource uses. Set: no instance is created (module connect_us_east_1 is off). Null: connect_us_east_1 creates a new instance."
  type        = string
  default     = null

  validation {
    condition     = var.connect_instance_arn == null || can(regex("^arn:aws:connect:[a-z0-9-]+:[0-9]{12}:instance/[0-9a-f-]{36}$", var.connect_instance_arn))
    error_message = "connect_instance_arn must look like arn:aws:connect:<region>:<account>:instance/<instance-id>."
  }

  validation {
    condition     = var.connect_instance_arn == null || try(split(":", var.connect_instance_arn)[3] == var.aws_region && split(":", var.connect_instance_arn)[4] == var.prod_us_account_id, false)
    error_message = "connect_instance_arn must be in aws_region and in the prod_us_account_id account."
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
  default     = "dev-japac"

  validation {
    condition     = var.environment == "dev-japac"
    error_message = "The dev-japac deployment must use the dev-japac environment."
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

  # Application tag of the dev-japac Connect deployment (terraform.tfvars sets the same value).
  default = "btsgsd-dev-japac-eu-central-1"
}
