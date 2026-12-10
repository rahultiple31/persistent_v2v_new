module "lex_es_ES" {
  source = "../../modules-dev-sso/lex_qinconnect_locale"

  bot_id        = "RCKELE93XH"
  bot_name      = "BTSGSD-PROD-US-IT-Support_Agent"
  locale_id     = "es_ES"
  alias_id      = "W64U0WXHCF"
  assistant_arn = "arn:aws:wisdom:us-east-1:518902362956:assistant/bc274e3f-380d-45e7-968f-2d19f92acd74"

  delete_intents = ["voicemail", "virtualQueue", "repeat"]
}

resource "terraform_data" "lex_it_support_hi_in_cleanup" {
  triggers_replace = {
    configuration = jsonencode({
      account_id = "518902362956"
      region     = "us-east-1"
      bot_id     = "RCKELE93XH"
      bot_name   = "BTSGSD-PROD-US-IT-Support_Agent"
      locale_id  = "hi_IN"
    })
    script_hash = filesha256("${path.module}/../../modules-dev-sso/lex_bot_version/delete_draft_locale.py")
  }

  provisioner "local-exec" {
    interpreter = ["python"]
    command     = abspath("${path.module}/../../modules-dev-sso/lex_bot_version/delete_draft_locale.py")

    environment = {
      LEX_CONFIGURATION = self.triggers_replace.configuration
    }
  }
}

module "lex_it_support_queue_es_ES" {
  source = "../../modules-dev-sso/lex_customer_queue_locale"

  configuration = {
    account_id = "518902362956"
    region     = "us-east-1"
    bot_id     = "RD35A35EAU"
    bot_name   = "BTSGSD-PROD-US-customerQueueFlowBot"
    locale_id  = "es_ES"
    alias_id   = "HJAVDZTZBO"
  }

  intents = {
    repeat = [
      "repite",
      "\u00BFpodr\u00EDas repetirlo?",
      "repite, por favor",
      "\u00BFpuedes repetir eso?",
      "\u00BFpodr\u00EDas repetirlo, por favor?",
      "repite la pregunta",
      "no lo he o\u00EDdo",
      "se me ha escapado",
      "dilo otra vez",
      "\u00BFqu\u00E9 era eso?",
      "Perd\u00F3n.",
      "Rep\u00EDtelo, por favor.",
      "\u00BFPuedes volver a decirlo?",
    ]

    virtualQueue = [
      "cola virtual",
      "llamada de recordatorio",
      "ll\u00E1mame",
      "quiero que me llamen",
      "solicitar una llamada de recordatorio",
      "mantener mi lugar en la cola",
      "conservar mi posici\u00F3n en la cola",
      "guardar mi lugar en la cola",
      "que alguien me llame",
      "llamada de recordatorio, por favor",
    ]

    voicemail = [
      "buz\u00F3n de voz",
      "dejar un mensaje de voz",
      "Quiero dejar un mensaje de voz",
      "d\u00E9jeme dejar un mensaje",
      "dejar un mensaje",
      "escuchar un mensaje",
      "enviar un mensaje de voz",
      "grabar un mensaje",
      "Me gustar\u00EDa dejar un mensaje",
      "buz\u00F3n de voz, por favor",
    ]
  }
}

module "lex_yes_no_es_ES" {
  source = "../../modules-dev-sso/lex_yes_no_locale"

  configuration = {
    account_id = "518902362956"
    region     = "us-east-1"
    bot_id     = "QT2GQYM5TT"
    bot_name   = "BTSGSD-PROD-US-yesNo"
    locale_id  = "es_ES"
    alias_id   = "6NLNDQWUJ8"

    intent_hooks = {
      dialog_enabled     = true
      fulfillment_active = true
    }
    configure_fallback_intent = true

    intents = {
      repeat = [
        "repite",
        "\u00BFpodr\u00EDas repetirlo?",
        "repite, por favor",
        "\u00BFpuedes repetir eso?",
        "\u00BFpodr\u00EDas repetirlo, por favor?",
        "repite la pregunta",
        "no lo he o\u00EDdo",
        "se me ha escapado",
        "dilo otra vez",
        "\u00BFqu\u00E9 era eso?",
        "Perd\u00F3n.",
        "Rep\u00EDtelo, por favor.",
        "\u00BFPuedes volver a decirlo?",
      ]

      yes = [
        "s\u00ED",
        "claro",
        "vale",
        "me parece bien",
        "s\u00ED, claro",
        "s\u00ED, \u00BFpor qu\u00E9 no?",
        "afirmativo",
        "por supuesto",
        "exactamente",
        "de acuerdo",
        "s\u00ED, por favor",
        "s\u00ED, estoy satisfecho",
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
  }
}

module "lex_it_support_pt_PT" {
  source = "../../modules-dev-sso/lex_qinconnect_locale"

  bot_id        = "RCKELE93XH"
  bot_name      = "BTSGSD-PROD-US-IT-Support_Agent"
  locale_id     = "pt_PT"
  alias_id      = "W64U0WXHCF"
  assistant_arn = "arn:aws:wisdom:us-east-1:518902362956:assistant/bc274e3f-380d-45e7-968f-2d19f92acd74"

  delete_intents = ["voicemail", "virtualQueue", "repeat"]
}

module "lex_customer_queue_pt_PT" {
  source = "../../modules-dev-sso/lex_customer_queue_locale"

  configuration = {
    account_id = "518902362956"
    region     = "us-east-1"
    bot_id     = "RD35A35EAU"
    bot_name   = "BTSGSD-PROD-US-customerQueueFlowBot"
    locale_id  = "pt_PT"
    alias_id   = "HJAVDZTZBO"
  }

  intents = {
    repeat = [
      "repete",
      "podes repetir?",
      "podes repetir, por favor?",
      "repete a pergunta",
      "n\u00E3o ouvi isso",
      "n\u00E3o percebi",
      "o que foi isso?",
      "desculpa",
      "repete, por favor",
      "podes repetir isso?",
    ]

    virtualQueue = [
      "fila de espera virtual",
      "liga\u00E7\u00E3o de retorno",
      "ligue-me de volta",
      "Quero que me liguem de volta",
      "solicitar uma liga\u00E7\u00E3o de retorno",
      "manter o meu lugar na fila de espera",
      "manter a minha posi\u00E7\u00E3o na fila de espera",
      "guardar o meu lugar na fila de espera",
      "que algu\u00E9m me ligue de volta",
      "liga\u00E7\u00E3o de retorno, por favor",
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
}

module "lex_yes_no_pt_PT" {
  source = "../../modules-dev-sso/lex_yes_no_locale"

  configuration = {
    account_id = "518902362956"
    region     = "us-east-1"
    bot_id     = "QT2GQYM5TT"
    bot_name   = "BTSGSD-PROD-US-yesNo"
    locale_id  = "pt_PT"
    alias_id   = "6NLNDQWUJ8"

    intent_hooks = {
      dialog_enabled     = true
      fulfillment_active = true
    }
    configure_fallback_intent = true

    intents = {
      repeat = [
        "repete",
        "podes repetir?",
        "podes repetir, por favor?",
        "repete a pergunta",
        "n\u00E3o ouvi isso",
        "n\u00E3o percebi",
        "o que foi isso?",
        "desculpa",
        "repete, por favor",
        "podes repetir isso?",
      ]

      yes = [
        "sim",
        "claro",
        "ok",
        "concordo",
        "parece-me bem",
        "sim, claro",
        "sim, porque n\u00E3o",
        "afirmativo",
        "absolutamente",
        "exatamente",
        "sim, por favor",
        "sim, estou satisfeito",
      ]

      no = [
        "n\u00E3o, n\u00E3o propriamente",
        "n\u00E3o",
        "de todo",
        "n\u00E3o quero",
        "j\u00E1 disse que n\u00E3o",
        "n\u00E3o, obrigado",
        "n\u00E3o, n\u00E3o",
        "recusar",
        "insatisfeito",
      ]

      dtmf = ["1", "2"]
    }
  }
}
