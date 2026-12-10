variable "configuration" {
  description = "Existing Lex V2 bot, locale, sample utterances, and optional intent hooks to configure."
  type = object({
    account_id = string
    region     = string
    bot_id     = string
    bot_name   = string
    locale_id  = string
    alias_id   = optional(string)
    intents    = map(set(string))

    configure_fallback_intent = optional(bool, false)
    intent_hooks = optional(object({
      dialog_enabled     = bool
      fulfillment_active = bool
    }))
  })

  validation {
    condition     = !var.configuration.configure_fallback_intent || var.configuration.intent_hooks != null
    error_message = "Configuring FallbackIntent requires intent_hooks."
  }
}
