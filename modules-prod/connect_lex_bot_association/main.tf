# Adds an existing Lex V2 bot alias to the Connect instance's Lex bot list.
# prod-us uses it for the IT Support bot: its alias is created by
# modules-prod/lex_bot/configure_it_support.py outside Terraform state, and
# that script sets the alias resource policy but does not associate the bot.
# The alias is resolved by bot and alias name (read-only AWS CLI calls).

terraform {
  required_version = "<= 1.17.3"
  required_providers {
    awscc = {
      source = "hashicorp/awscc"
      version = "<= 1.112.0"
    }
    external = {
      source = "hashicorp/external"
      version = "<= 2.4.2"
    }
  }
}

variable "instance_arn" {
  description = "Prod Connect instance ARN."
  type        = string
}

variable "bot_name" {
  type = string
}

variable "alias_name" {
  type = string
}

variable "python_executable" {
  type    = string
  default = "python3"
}

data "external" "alias" {
  program = [var.python_executable, abspath("${path.module}/../../scripts/resolve-lex-bot-alias.py")]
  query = {
    bot_name   = var.bot_name
    alias_name = var.alias_name
    account_id = split(":", var.instance_arn)[4]
    region     = split(":", var.instance_arn)[3]
  }
}

resource "awscc_connect_integration_association" "lex" {
  instance_id      = var.instance_arn
  integration_arn  = data.external.alias.result.alias_arn
  integration_type = "LEX_BOT"
}

output "alias_arn" {
  value = data.external.alias.result.alias_arn
}
