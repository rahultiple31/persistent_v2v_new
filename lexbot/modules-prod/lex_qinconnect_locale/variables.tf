variable "bot_id" {
  description = "ID of the existing Lex V2 bot."
  type        = string
}

variable "bot_name" {
  description = "Expected name of the existing Lex V2 bot."
  type        = string
}

variable "locale_id" {
  description = "Lex V2 locale to configure."
  type        = string
}

variable "alias_id" {
  description = "Existing Lex V2 alias to update to the published bot version."
  type        = string
  default     = null
}

variable "assistant_arn" {
  description = "Amazon Q in Connect assistant ARN for the locale's intent."
  type        = string
}

variable "delete_intents" {
  description = "Names of obsolete intents to remove from the configured draft locale."
  type        = set(string)
  default     = []
}
