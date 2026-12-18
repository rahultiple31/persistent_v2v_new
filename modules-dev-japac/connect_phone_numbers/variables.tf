variable "instance_arn" {
  description = "ARN of the Connect instance the numbers are claimed for."
  type        = string

  validation {
    condition     = can(regex("^arn:aws:connect:[a-z0-9-]+:[0-9]{12}:instance/[0-9a-f-]{36}$", var.instance_arn))
    error_message = "instance_arn must be an Amazon Connect instance ARN."
  }
}

variable "phone_numbers" {
  description = <<-EOT
    Numbers to claim, by key (e.g. uk, nl):
      country_code - ISO 3166-1 alpha-2 code, e.g. GB, NL
      type         - DID or TOLL_FREE
      prefix       - optional E.164 prefix (e.g. +4420); null = any number of the country
      description  - unique description; layer 7 finds the number by it
  EOT
  type = map(object({
    country_code = string
    type         = optional(string, "DID")
    prefix       = optional(string)
    description  = string
  }))

  validation {
    condition = alltrue([
      for number in values(var.phone_numbers) :
      can(regex("^[A-Z]{2}$", number.country_code)) && contains(["DID", "TOLL_FREE"], number.type)
      && (number.prefix == null || can(regex("^\\+[1-9][0-9]{0,14}$", number.prefix)))
    ])
    error_message = "Each number needs a 2-letter country_code (e.g. GB), type DID or TOLL_FREE, and an E.164 prefix or null."
  }

  validation {
    condition     = length(distinct([for number in values(var.phone_numbers) : number.description])) == length(var.phone_numbers)
    error_message = "Each number needs a unique description (layer 7 finds the number by it)."
  }
}

variable "tags" {
  description = "Tags for the claimed numbers."
  type        = map(string)
  default     = {}
}
