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

    intent_hooks = optional(object({
      dialog_enabled     = bool
      fulfillment_active = bool
    }))
  })
}
