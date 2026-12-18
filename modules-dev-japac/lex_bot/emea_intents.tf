# EMEA locales of the yesNo and customerQueueFlowBot bots (emea_bot_type):
#   en_GB  English (United Kingdom)
#   es_ES  Spanish (Spain)
#   pt_PT  Portuguese (Portugal)
#   nl_NL  Dutch (Netherlands)
#   de_DE  German (Germany)
#   fr_FR  French (France)
#   it_IT  Italian (Italy)
# Every locale is configured by terraform_data.script_locale (fr_ca.tf,
# configure_french_locale.py): intents with these utterances, dialog and
# fulfillment code hooks on, the built-in FallbackIntent hooks on, then a build.
#
# en_GB, es_ES and pt_PT reuse the existing en_US, es_ES and pt_PT utterance
# sets (english_intents.tf, customer_queue_english_intents.tf, fr_ca.tf).
# distinct() removes exact duplicate utterances.

locals {
  emea_utterances = {

    # ========================================================
    # en_GB - English (United Kingdom)
    # ========================================================

    en_GB = {
      repeat       = local.english_yesno_intents.repeat
      yes          = local.english_yesno_intents.yes
      no           = local.english_yesno_intents.no
      dtmf         = ["1", "2"]
      virtualQueue = local.english_customer_queue_intents.virtualQueue
      voicemail    = local.english_customer_queue_intents.voicemail
    }

    # ========================================================
    # es_ES - Spanish (Spain)
    # ========================================================

    es_ES = {
      repeat       = local.spain_spanish_repeat_utterances
      yes          = local.spain_spanish_yesno_intents.yes
      no           = local.spain_spanish_yesno_intents.no
      dtmf         = ["1", "2"]
      virtualQueue = local.spain_spanish_customer_queue_intents.virtualQueue
      voicemail    = local.spain_spanish_customer_queue_intents.voicemail
    }

    # ========================================================
    # pt_PT - Portuguese (Portugal)
    # ========================================================

    pt_PT = {
      repeat       = local.portugal_portuguese_repeat_utterances
      yes          = local.portugal_portuguese_yesno_intents.yes
      no           = local.portugal_portuguese_yesno_intents.no
      dtmf         = ["1", "2"]
      virtualQueue = local.portugal_portuguese_customer_queue_intents.virtualQueue
      voicemail    = local.portugal_portuguese_customer_queue_intents.voicemail
    }

    # ========================================================
    # nl_NL - Dutch (Netherlands)
    # ========================================================

    nl_NL = {
      repeat = [
        "kun je dat herhalen?",
        "kun je dat nog eens zeggen?",
        "zeg dat nog eens",
        "zou je dat alsjeblieft willen herhalen?",
        "zou je dat willen herhalen?",
        "dat heb ik niet gehoord",
        "dat heb ik gemist",
        "pardon",
        "herhaal dat alsjeblieft",
        "herhaal",
        "herhaal alsjeblieft",
        "herhaal de vraag",
        "zeg het nog eens",
        "wat was dat?",
      ]

      yes = [
        "absoluut",
        "zeker",
        "klopt",
        "prima",
        "oké",
        "klinkt goed",
        "natuurlijk",
        "ja",
        "ja, natuurlijk",
        "ja hoor",
        "ja, ik ben tevreden",
        "ja, graag",
        "ja, waarom niet",
        "yupp",
      ]

      no = [
        "weigeren",
        "wil niet",
        "ik heb nee gezegd",
        "niets",
        "neeho",
        "nee",
        "nee nee",
        "nee, bedankt",
        "niet tevreden",
      ]

      dtmf = ["1", "2"]

      virtualQueue = [
        "Ik wil dat er teruggebeld wordt",
        "bel me terug",
        "terugbellen",
        "graag terugbellen",
        "laat iemand me terugbellen",
        "houd mijn plaats in de wachtrij vrij",
        "houd mijn plaats in de rij vrij",
        "vraag om teruggebeld te worden",
        "bewaar mijn plaats in de wachtrij",
        "virtuele wachtrij",
      ]

      voicemail = [
        "Ik wil een voicemail inspreken",
        "Ik wil graag een bericht achterlaten",
        "een bericht achterlaten",
        "een voicemail inspreken",
        "mij een bericht laten achterlaten",
        "een bericht opnemen",
        "een voicemail versturen",
        "een bericht aannemen",
        "voicemail",
        "voicemail alstublieft",
      ]
    }

    # ========================================================
    # de_DE - German (Germany)
    # ========================================================

    de_DE = {
      repeat = [
        "Könntest du das wiederholen?",
        "Könntest du das noch einmal sagen?",
        "Wie bitte?",
        "Könntest du das bitte wiederholen?",
        "Das habe ich nicht gehört.",
        "Das habe ich überhört.",
        "Bitte wiederhole das.",
        "Bitte sag das noch einmal.",
        "Wiederhole das.",
        "Wiederhole das bitte.",
        "Wiederhole die Frage.",
        "Sag es noch einmal.",
        "Sag das noch einmal.",
        "Was war das?",
      ]

      yes = [
        "auf jeden Fall",
        "ja",
        "richtig",
        "gut",
        "ok",
        "okay",
        "klingt gut",
        "klar",
        "ja, klar",
        "ja, ich bin zufrieden",
        "ja, bitte",
        "ja, warum nicht",
        "yupp",
      ]

      no = [
        "ablehnen",
        "will nicht",
        "ich habe Nein gesagt",
        "nada",
        "nö",
        "nein",
        "nein, nein",
        "nö, danke",
        "nicht zufrieden",
      ]

      dtmf = ["1", "2"]

      virtualQueue = [
        "Ich möchte einen Rückruf",
        "Rufen Sie mich zurück",
        "Rückruf",
        "Bitte einen Rückruf",
        "Lassen Sie mich zurückrufen",
        "Halten Sie meinen Platz in der Warteschlange frei",
        "Behalten Sie meinen Platz in der Warteschlange",
        "Rückruf anfordern",
        "Meinen Platz in der Warteschlange sichern",
        "Virtuelle Warteschlange",
      ]

      voicemail = [
        "Ich möchte eine Sprachnachricht hinterlassen",
        "Ich möchte eine Nachricht hinterlassen",
        "Eine Nachricht hinterlassen",
        "Eine Sprachnachricht hinterlassen",
        "Lassen Sie mich eine Nachricht hinterlassen",
        "Eine Nachricht aufnehmen",
        "Eine Sprachnachricht senden",
        "Eine Nachricht entgegennehmen",
        "Sprachnachricht",
        "Bitte die Sprachnachricht",
      ]
    }

    # ========================================================
    # fr_FR - French (France)
    # ========================================================

    fr_FR = {
      repeat = [
        "Pouvez-vous répéter cela ?",
        "Pouvez-vous redire cela ?",
        "Répétez, s'il vous plaît.",
        "Pourriez-vous répéter, s'il vous plaît ?",
        "Pourriez-vous répéter ?",
        "Je n'ai pas entendu ça.",
        "J'ai raté ça.",
        "Pardon ?",
        "Redites-le, s'il vous plaît.",
        "Répétez.",
        "Répétez la question.",
        "Redites-le.",
        "Qu'est-ce que c'était ?",
      ]

      yes = [
        "tout à fait",
        "oui",
        "exactement",
        "très bien",
        "ok",
        "d'accord",
        "ça me va",
        "bien sûr",
        "ouais",
        "ouais, bien sûr",
        "oui, ça me convient",
        "oui, s'il vous plaît",
        "oui, bien sûr",
        "oui, pourquoi pas",
        "yupp",
      ]

      no = [
        "refuser",
        "ne pas vouloir",
        "j'ai dit non",
        "rien",
        "non",
        "non, non",
        "non, merci",
        "pas satisfait",
      ]

      dtmf = ["1", "2"]

      virtualQueue = [
        "Je souhaite être rappelé",
        "rappelez-moi",
        "rappel",
        "rappel, s'il vous plaît",
        "demandez à quelqu'un de me rappeler",
        "gardez ma place dans la file d'attente",
        "gardez ma place dans la file",
        "demander à être rappelé",
        "enregistrer ma place dans la file d'attente",
        "file d'attente virtuelle",
      ]

      voicemail = [
        "Je souhaite laisser un message vocal",
        "Je voudrais laisser un message",
        "laisser un message",
        "laisser un message vocal",
        "me permettre de laisser un message",
        "enregistrer un message",
        "envoyer un message vocal",
        "prendre un message",
        "messagerie vocale",
        "messagerie vocale, s'il vous plaît",
      ]
    }

    # ========================================================
    # it_IT - Italian (Italy)
    # ========================================================

    it_IT = {
      repeat = [
        "puoi ripetere?",
        "puoi dirlo di nuovo?",
        "ripeti, per favore",
        "potresti ripetere, per favore?",
        "potresti ripetere?",
        "non ho sentito",
        "mi è sfuggito",
        "scusa",
        "ripeti",
        "ripeti la domanda",
        "dillo di nuovo",
        "che cos'era?",
      ]

      yes = [
        "assolutamente",
        "sì",
        "giusto",
        "va bene",
        "ok",
        "okay",
        "mi sembra una buona idea",
        "certo",
        "sì, certo",
        "sì, esatto",
        "sì, sono soddisfatto",
      ]

      no = [
        "rifiutare",
        "non voglio",
        "ho detto di no",
        "niente",
        "nahh",
        "no",
        "no no",
        "no, grazie",
        "non sono soddisfatto",
      ]

      dtmf = ["1", "2"]

      virtualQueue = [
        "Voglio essere richiamato",
        "richiamami",
        "richiamata",
        "richiamami, per favore",
        "fai in modo che qualcuno mi richiami",
        "mantieni la mia posizione in coda",
        "mantieni il mio posto in fila",
        "richiedi una richiamata",
        "salva il mio posto in coda",
        "coda virtuale",
      ]

      voicemail = [
        "Voglio lasciare un messaggio vocale",
        "Vorrei lasciare un messaggio",
        "lasciare un messaggio",
        "lasciare un messaggio vocale",
        "fammi lasciare un messaggio",
        "registrare un messaggio",
        "inviare un messaggio vocale",
        "prendere un messaggio",
        "messaggio vocale",
        "messaggio vocale, per favore",
      ]
    }
  }

  # ----------------------------------------------------------
  # Intents of each bot type, per locale
  # ----------------------------------------------------------

  emea_yesno_intents = {
    for locale, samples in local.emea_utterances :
    locale => tomap({
      repeat = distinct(samples.repeat)
      yes    = distinct(samples.yes)
      no     = distinct(samples.no)
      dtmf   = distinct(samples.dtmf)
    })
  }

  emea_customer_queue_intents = {
    for locale, samples in local.emea_utterances :
    locale => tomap({
      repeat       = distinct(samples.repeat)
      virtualQueue = distinct(samples.virtualQueue)
      voicemail    = distinct(samples.voicemail)
    })
  }

  # Intents of this bot (empty when emea_bot_type is null).
  emea_selected_intents = {
    for locale in keys(local.emea_utterances) :
    locale => (
      var.emea_bot_type == "customerQueueFlowBot"
      ? local.emea_customer_queue_intents[locale]
      : local.emea_yesno_intents[locale]
    )
    if var.emea_bot_type != null
  }
}
