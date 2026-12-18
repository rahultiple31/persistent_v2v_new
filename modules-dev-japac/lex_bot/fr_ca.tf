# Script-configured locales for the yesNo and customerQueueFlowBot bots:
#   fr_CA  French (Canada)
#   es_ES  Spanish (Spain)
#   pt_PT  Portuguese (Portugal)
# Each locale gets the en_US intents (repeat/yes/no/dtmf or
# repeat/virtualQueue/voicemail) with these utterances, dialog and fulfillment
# code hooks on, and the built-in FallbackIntent hooks on; then it is built
# (configure_french_locale.py, which takes any locale). The alias version is
# republished afterwards (alias.tf). Utterances for es_ES and pt_PT are from
# the team's sheet (lexbot.zip, README).
#
# EMEA bots (var.emea_bot_type set): all seven locales (en_GB, es_ES, pt_PT,
# nl_NL, de_DE, fr_FR, it_IT) are script locales, with the intents from
# emea_intents.tf.

locals {
  french_repeat_utterances = [
    "répète",
    "pourrais-tu répéter?",
    "répète, s’il te plaît",
    "peux-tu répéter ça?",
    "redis-le",
    "pourrais-tu répéter, s’il te plaît?",
    "répète la question",
    "je n’ai pas entendu ça",
    "j’ai raté ça",
    "qu’est-ce que c’était?",
    "pardon",
    "peux-tu redire ça?",
  ]

  french_customer_queue_intents = {
    repeat = local.french_repeat_utterances

    virtualQueue = [
      "file d'attente virtuelle",
      "rappel",
      "rappelez-moi",
      "Je veux qu'on me rappelle",
      "demander un rappel",
      "garder ma place dans la file d'attente",
      "conserver ma position dans la file d'attente",
      "enregistrer ma place dans la file d'attente",
      "que quelqu'un me rappelle",
      "rappel, s'il vous plaît",
    ]

    voicemail = [
      "messagerie vocale",
      "laisser un message vocal",
      "Je veux laisser un message vocal",
      "laissez-moi laisser un message",
      "laisser un message",
      "prendre un message",
      "envoyer un message vocal",
      "enregistrer un message",
      "J’aimerais laisser un message",
      "messagerie vocale, s’il vous plaît",
    ]
  }
  french_yesno_intents = {
    repeat = local.french_repeat_utterances

    yes = [
      "oui",
      "ouais",
      "bien sûr",
      "ok",
      "d’accord",
      "ça me semble bien",
      "oui, bien sûr",
      "ouais, bien sûr",
      "oui, pourquoi pas",
      "affirmatif",
      "absolument",
      "exactement",
      "oui, s’il te plaît",
      "oui, je suis satisfait",
    ]

    no = [
      "non",
      "non, pas vraiment",
      "rien du tout",
      "je ne veux pas",
      "j’ai dit non",
      "non merci",
      "non, non",
      "refuser",
      "pas satisfait",
    ]

    dtmf = ["1", "2"]
  }

  # es_ES: Spanish (Spain).
  spain_spanish_repeat_utterances = [
    "repite",
    "¿podrías repetirlo?",
    "repite, por favor",
    "¿puedes repetir eso?",
    "¿podrías repetirlo, por favor?",
    "repite la pregunta",
    "no lo he oído",
    "se me ha escapado",
    "dilo otra vez",
    "¿qué era eso?",
    "Perdón.",
    "Repítelo, por favor.",
    "¿Puedes volver a decirlo?",
  ]

  spain_spanish_customer_queue_intents = {
    repeat = local.spain_spanish_repeat_utterances

    virtualQueue = [
      "cola virtual",
      "llamada de recordatorio",
      "llámame",
      "quiero que me llamen",
      "solicitar una llamada de recordatorio",
      "mantener mi lugar en la cola",
      "conservar mi posición en la cola",
      "guardar mi lugar en la cola",
      "que alguien me llame",
      "llamada de recordatorio, por favor",
    ]

    voicemail = [
      "buzón de voz",
      "dejar un mensaje de voz",
      "Quiero dejar un mensaje de voz",
      "déjeme dejar un mensaje",
      "dejar un mensaje",
      "escuchar un mensaje",
      "enviar un mensaje de voz",
      "grabar un mensaje",
      "Me gustaría dejar un mensaje",
      "buzón de voz, por favor",
    ]
  }

  spain_spanish_yesno_intents = {
    repeat = local.spain_spanish_repeat_utterances

    yes = [
      "sí",
      "claro",
      "vale",
      "me parece bien",
      "sí, claro",
      "sí, ¿por qué no?",
      "afirmativo",
      "por supuesto",
      "exactamente",
      "de acuerdo",
      "sí, por favor",
      "sí, estoy satisfecho",
    ]

    no = [
      "no, la verdad es que no",
      "no",
      "nada de nada",
      "no quiero",
      "ya he dicho que no",
      "no, gracias",
      "no, no",
      "rechazar",
      "no estoy satisfecho",
    ]

    dtmf = ["1", "2"]
  }

  # pt_PT: Portuguese (Portugal).
  portugal_portuguese_repeat_utterances = [
    "repete",
    "podes repetir?",
    "podes repetir, por favor?",
    "repete a pergunta",
    "não ouvi isso",
    "não percebi",
    "o que foi isso?",
    "desculpa",
    "repete, por favor",
    "podes repetir isso?",
  ]

  portugal_portuguese_customer_queue_intents = {
    repeat = local.portugal_portuguese_repeat_utterances

    virtualQueue = [
      "fila de espera virtual",
      "ligação de retorno",
      "ligue-me de volta",
      "Quero que me liguem de volta",
      "solicitar uma ligação de retorno",
      "manter o meu lugar na fila de espera",
      "manter a minha posição na fila de espera",
      "guardar o meu lugar na fila de espera",
      "que alguém me ligue de volta",
      "ligação de retorno, por favor",
    ]

    voicemail = [
      "correio de voz",
      "deixar uma mensagem de voz",
      "Quero deixar uma mensagem de voz",
      "deixem-me deixar uma mensagem",
      "deixar uma mensagem",
      "ouvir uma mensagem",
      "enviar uma mensagem de voz",
      "gravar uma mensagem",
      "Gostaria de deixar uma mensagem",
      "correio de voz, por favor",
    ]
  }

  portugal_portuguese_yesno_intents = {
    repeat = local.portugal_portuguese_repeat_utterances

    yes = [
      "sim",
      "claro",
      "ok",
      "concordo",
      "parece-me bem",
      "sim, claro",
      "sim, porque não",
      "afirmativo",
      "absolutamente",
      "exatamente",
      "sim, por favor",
      "sim, estou satisfeito",
    ]

    no = [
      "não, não propriamente",
      "não",
      "de todo",
      "não quero",
      "já disse que não",
      "não, obrigado",
      "não, não",
      "recusar",
      "insatisfeito",
    ]

    dtmf = ["1", "2"]
  }

  # Locale => intents for this bot type (tomap: both branches need one type).
  # EMEA bots: emea_selected_intents (emea_intents.tf) replaces es_ES and
  # pt_PT and adds en_GB, nl_NL, de_DE, fr_FR and it_IT.
  script_locale_intents = merge(
    {
      fr_CA = var.publish_customer_queue_version ? tomap(local.french_customer_queue_intents) : tomap(local.french_yesno_intents)
      es_ES = var.publish_customer_queue_version ? tomap(local.spain_spanish_customer_queue_intents) : tomap(local.spain_spanish_yesno_intents)
      pt_PT = var.publish_customer_queue_version ? tomap(local.portugal_portuguese_customer_queue_intents) : tomap(local.portugal_portuguese_yesno_intents)
    },
    local.emea_selected_intents
  )

  # Only the yesNo and customerQueueFlowBot bots (the IT Support bot configures
  # its locales in configure_it_support.py). EMEA bots: every locale.
  script_locales = var.emea_bot_type != null ? var.locale_ids : (
    (var.publish_yesno_version || var.publish_customer_queue_version) ? (
      setintersection(var.locale_ids, toset(keys(local.script_locale_intents)))
    ) : toset([])
  )
}

data "aws_caller_identity" "locale" {}

resource "terraform_data" "script_locale" {
  for_each = local.script_locales

  triggers_replace = {
    configuration = jsonencode({
      account_id = data.aws_caller_identity.locale.account_id
      region     = data.aws_region.current.region
      bot_id     = aws_lexv2models_bot.this.id
      bot_name   = var.bot_name
      locale_id  = aws_lexv2models_bot_locale.this[each.key].locale_id
      intents    = local.script_locale_intents[each.key]
    })
    script_hash = filesha256("${path.module}/configure_french_locale.py")
    cli_hash    = filesha256("${path.module}/lex_cli.py")
    locale_hash = sha256(jsonencode({
      confidence_threshold = aws_lexv2models_bot_locale.this[each.key].n_lu_intent_confidence_threshold
      voice_settings       = aws_lexv2models_bot_locale.this[each.key].voice_settings
    }))
  }

  provisioner "local-exec" {
    interpreter = [var.python_executable]
    command     = abspath("${path.module}/configure_french_locale.py")

    environment = {
      LEX_CONFIGURATION = self.triggers_replace.configuration
    }
  }

  depends_on = [
    aws_lexv2models_bot_version.yesno_version_1,
    terraform_data.customer_queue_locale_build,
  ]
}

# The French locale was configured as terraform_data.french_locale[0]; keep it
# (no re-run) under its new address.
moved {
  from = terraform_data.french_locale[0]
  to   = terraform_data.script_locale["fr_CA"]
}

# Single-instance stand-in for script_locale in replace_triggered_by
# (alias.tf). Its input changes whenever a script locale is added, removed or
# replaced, so the alias bot version is rebuilt after the change.
resource "terraform_data" "french_locale_trigger" {
  input = length(terraform_data.script_locale) == 0 ? "no-fr_CA" : join(",", [
    for locale in sort(keys(terraform_data.script_locale)) : "${locale}=${terraform_data.script_locale[locale].id}"
  ])
}
