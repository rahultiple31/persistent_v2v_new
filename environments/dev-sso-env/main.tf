module "lex_fr_ca" {
  source = "../../modules-dev-sso/lex_qinconnect_locale"

  bot_id        = "RCKELE93XH"
  bot_name      = "btsgsd-IT-Support_Agent-dev"
  locale_id     = "fr_CA"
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
      bot_name   = "btsgsd-IT-Support_Agent-dev"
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

module "lex_it_support_queue_fr_ca" {
  source = "../../modules-dev-sso/lex_customer_queue_locale"

  configuration = {
    account_id = "518902362956"
    region     = "us-east-1"
    bot_id     = "RD35A35EAU"
    bot_name   = "BTSGSD-SSO-US-customerQueueFlowBot"
    locale_id  = "fr_CA"
    alias_id   = "HJAVDZTZBO"
  }
}

module "lex_yes_no_fr_ca" {
  source = "../../modules-dev-sso/lex_yes_no_locale"

  configuration = {
    account_id = "518902362956"
    region     = "us-east-1"
    bot_id     = "QT2GQYM5TT"
    bot_name   = "BTSGSD-SSO-US-yesNo"
    locale_id  = "fr_CA"
    alias_id   = "6NLNDQWUJ8"

    intent_hooks = {
      dialog_enabled     = true
      fulfillment_active = true
    }
    configure_fallback_intent = true

    intents = {
      repeat = [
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
}
