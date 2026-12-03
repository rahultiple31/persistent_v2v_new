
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
}

data "aws_caller_identity" "locale" {}

resource "terraform_data" "french_locale" {
  count = contains(var.locale_ids, "fr_CA") && (
    var.publish_yesno_version || var.publish_customer_queue_version
  ) ? 1 : 0

  triggers_replace = {
    configuration = jsonencode({
      account_id = data.aws_caller_identity.locale.account_id
      region     = data.aws_region.current.region
      bot_id     = aws_lexv2models_bot.this.id
      bot_name   = var.bot_name
      locale_id  = aws_lexv2models_bot_locale.this["fr_CA"].locale_id
      intents = var.publish_customer_queue_version ? (
        tomap(local.french_customer_queue_intents)
      ) : tomap(local.french_yesno_intents)
    })
    script_hash = filesha256("${path.module}/configure_french_locale.py")
    cli_hash    = filesha256("${path.module}/lex_cli.py")
    locale_hash = sha256(jsonencode({
      confidence_threshold = aws_lexv2models_bot_locale.this["fr_CA"].n_lu_intent_confidence_threshold
      voice_settings       = aws_lexv2models_bot_locale.this["fr_CA"].voice_settings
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
