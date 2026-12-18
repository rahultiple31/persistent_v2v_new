# Claims phone numbers in an existing Amazon Connect instance (dev-japac layer
# 6d). AWS picks the actual number: the first available one for the country,
# type and optional prefix. Other layers do not reference this module (each
# module has its own state); layer 7 finds a claimed number by its country,
# type and description (scripts/resolve-connect-claimed-phone-number.py).
#
# prevent_destroy: releasing a claimed number gives it back to AWS and it
# cannot be claimed again, so a plan that would release one fails instead.

terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.21"
    }
  }
}

resource "aws_connect_phone_number" "this" {
  for_each = var.phone_numbers

  target_arn   = var.instance_arn
  country_code = each.value.country_code
  type         = each.value.type
  prefix       = each.value.prefix
  description  = each.value.description
  tags         = merge(var.tags, { Name = each.value.description })

  lifecycle {
    prevent_destroy = true
  }
}
