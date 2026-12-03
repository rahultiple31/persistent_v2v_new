"""Configure and build the Terraform-managed French Canadian DRAFT locale."""

import json
import os
from functools import partial

from lex_cli import aws, list_items


def main():
    config = json.loads(os.environ["LEX_CONFIGURATION"])
    lex = partial(aws, config["region"], "lexv2-models")
    scope = {
        "botId": config["bot_id"],
        "botVersion": "DRAFT",
        "localeId": config["locale_id"],
    }

    identity = aws(config["region"], "sts", "get-caller-identity")
    if identity["Account"] != config["account_id"]:
        raise RuntimeError("Unexpected AWS account.")
    if lex("describe-bot", botId=config["bot_id"])["botName"] != config["bot_name"]:
        raise RuntimeError("Unexpected Lex bot.")

    locale = lex("describe-bot-locale", **scope)
    if locale["botLocaleStatus"] == "Creating":
        lex("wait", "bot-locale-created", **scope)
    elif locale["botLocaleStatus"] == "Building":
        lex("wait", "bot-locale-built", **scope)

    existing = {
        item["intentName"]: item["intentId"]
        for item in list_items(lex, "list-intents", "intentSummaries", **scope)
    }
    writable = None
    changed = False

    intents = dict(config["intents"])
    if "FallbackIntent" not in existing:
        raise RuntimeError("Lex did not return the built-in FallbackIntent.")
    intents["FallbackIntent"] = None

    for name, utterances in intents.items():
        intent_id = existing.get(name)
        intent = (
            lex("describe-intent", **scope, intentId=intent_id)
            if intent_id is not None else {}
        )
        hooks = {
            "dialogCodeHook": {**(intent.get("dialogCodeHook") or {}), "enabled": True},
            "fulfillmentCodeHook": {
                **(intent.get("fulfillmentCodeHook") or {}),
                "enabled": True,
                "active": True,
            },
        }
        updates = {"intentName": name, **hooks}
        if utterances is not None:
            updates["sampleUtterances"] = [{"utterance": value} for value in utterances]
        if intent_id is None:
            lex("create-intent", **scope, **updates)
        else:
            samples_match = utterances is None or (
                {item["utterance"] for item in intent.get("sampleUtterances", [])}
                == set(utterances)
            )
            hooks_match = all(intent.get(key) == value for key, value in hooks.items())
            if samples_match and hooks_match:
                continue

            # Carry forward writable intent settings before applying changes.
            if writable is None:
                writable = lex("update-intent", "--generate-cli-skeleton", "input")
            settings = {
                key: value for key, value in intent.items()
                if key in writable and key != "sampleUtterances" and value is not None
            }
            settings.update(scope)
            settings.update(intentId=intent_id, **updates)
            lex("update-intent", **settings)
        changed = True

    if changed or lex("describe-bot-locale", **scope)["botLocaleStatus"] != "Built":
        lex("build-bot-locale", **scope)
        lex("wait", "bot-locale-built", **scope)


if __name__ == "__main__":
    main()
