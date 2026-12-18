terraform {
  required_version = ">= 1.10.0, <= 1.17.3"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.100.0, <= 6.75.0"
    }
  }
}

variable "profile" {
  type = string

  validation {
    condition     = contains(["customer-number", "prompt"], var.profile)
    error_message = "profile must be customer-number or prompt."
  }
}

variable "connect_instance_arn" {
  type = string
}

variable "tags" {
  type    = map(string)
  default = {}
}

variable "template_bucket" {
  type = object({
    name                 = string
    regional_domain_name = string
  })
  default = null
}
