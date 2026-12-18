# Optional AI guardrail for the SupportAgent, and its published version.
# With var.guardrail null nothing is created and the agent keeps the guardrail
# ID copied from the source system agent, as before.
#
# prod-us: BTSGSD-DEV-JAPAC-Guardrails is created here with the settings of the
# console guardrail of 2026-12-10. The console one must be deleted before the
# apply, or the create fails on the name.

variable "guardrail" {
  description = "Optional AI guardrail attached to the agent (orchestration_ai_guardrail_id). Null keeps the source agent's guardrail ID."
  type = object({
    name                      = string
    description               = optional(string)
    blocked_input_messaging   = string
    blocked_outputs_messaging = string
    # One entry per filter type: HATE, INSULTS, SEXUAL, VIOLENCE, MISCONDUCT, PROMPT_ATTACK.
    content_filters = list(object({
      type            = string
      input_strength  = string
      output_strength = string
    }))
    # Managed word lists, e.g. ["PROFANITY"].
    managed_word_lists = optional(list(string), [])
    # Custom blocked words. Must not be empty when managed_word_lists is set:
    # the provider then sends "wordsConfig": [], which CreateAIGuardrail rejects
    # with BadRequestException (the list needs at least 1 entry; apply of
    # 2026-12-14 12:07 UTC). The console omits the field, so it has no such limit.
    words = optional(list(string), [])
  })
  default = null

  validation {
    condition     = var.guardrail == null ? true : (length(var.guardrail.managed_word_lists) == 0 || length(var.guardrail.words) > 0)
    error_message = "guardrail.words needs at least one word when managed_word_lists is set (CreateAIGuardrail rejects an empty custom-words list)."
  }

  validation {
    condition = var.guardrail == null ? true : alltrue([
      for filter in var.guardrail.content_filters :
      contains(["HATE", "INSULTS", "SEXUAL", "VIOLENCE", "MISCONDUCT", "PROMPT_ATTACK"], filter.type) &&
      contains(["NONE", "LOW", "MEDIUM", "HIGH"], filter.input_strength) &&
      contains(["NONE", "LOW", "MEDIUM", "HIGH"], filter.output_strength) &&
      (filter.type != "PROMPT_ATTACK" || filter.output_strength == "NONE")
    ])
    error_message = "content_filters: type must be HATE, INSULTS, SEXUAL, VIOLENCE, MISCONDUCT or PROMPT_ATTACK; strengths NONE, LOW, MEDIUM or HIGH; PROMPT_ATTACK output_strength must be NONE."
  }
}

resource "awscc_wisdom_ai_guardrail" "support" {
  count = var.guardrail == null ? 0 : 1

  assistant_id              = var.assistant_id
  name                      = var.guardrail.name
  description               = var.guardrail.description
  blocked_input_messaging   = var.guardrail.blocked_input_messaging
  blocked_outputs_messaging = var.guardrail.blocked_outputs_messaging

  content_policy_config = {
    filters_config = var.guardrail.content_filters
  }

  word_policy_config = length(var.guardrail.managed_word_lists) + length(var.guardrail.words) == 0 ? null : {
    managed_word_lists_config = length(var.guardrail.managed_word_lists) == 0 ? null : [for type in var.guardrail.managed_word_lists : { type = type }]
    words_config              = length(var.guardrail.words) == 0 ? null : [for text in var.guardrail.words : { text = text }]
  }
}

# A new guardrail version is published whenever the guardrail changes, the
# same way as the prompt version in main.tf.
resource "awscc_wisdom_ai_guardrail_version" "support" {
  count = var.guardrail == null ? 0 : 1

  assistant_id    = var.assistant_id
  ai_guardrail_id = awscc_wisdom_ai_guardrail.support[0].ai_guardrail_id

  lifecycle {
    create_before_destroy = true
    replace_triggered_by  = [awscc_wisdom_ai_guardrail.support[0]]
  }
}

locals {
  # Guardrail version attached to the agent; null = the source agent's guardrail.
  guardrail_version_id = var.guardrail == null ? try(local.source_configuration.OrchestrationAIGuardrailId, null) : awscc_wisdom_ai_guardrail_version.support[0].ai_guardrail_version_id
}
