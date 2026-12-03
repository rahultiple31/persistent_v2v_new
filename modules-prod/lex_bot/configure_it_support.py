# v2v_modules/lex_bot/configure_it_support.py
# Requires Python 3 and AWS CLI v2 supporting qInConnectIntentConfiguration,
# speechDetectionSensitivity and speakerDiarizationSettings.
# The deployment identity also needs lex:ListBuiltInIntents,
# lex:DescribeBotLocale and lex:UpdateBotLocale.
import json
import os
import subprocess
import time

def aws(service, *operation, **payload):
    command = [
        "aws", service, *operation,
        "--region", os.environ["AWS_REGION"], "--output", "json", "--no-cli-pager",
        "--cli-input-json", json.dumps(payload),
    ]
    result = subprocess.run(command, text=True, capture_output=True)
    if result.returncode:
        raise RuntimeError(result.stderr.strip())
    return json.loads(result.stdout) if result.stdout.strip() else {}


def q_in_connect_signature(locale):
    request = {"localeId": locale}

    while True:
        response = aws("lexv2-models", "list-built-in-intents", **request)

        for intent in response.get("builtInIntentSummaries", []):
            signature = intent["intentSignature"]
            if signature.casefold() == "amazon.qinconnectintent":
                return signature

        next_token = response.get("nextToken")
        if not next_token:
            break
        request["nextToken"] = next_token

    raise RuntimeError(
        "Amazon Q in Connect built-in intent was not returned "
        f"for locale {locale} in {os.environ['AWS_REGION']}. "
        "Confirm its availability before creating the intent."
    )


def main():
    bot_id = os.environ["LEX_BOT_ID"]
    config = json.loads(os.environ["LEX_CONFIGURATION"])
    account = aws("sts", "get-caller-identity")["Account"]
    _, partition, _, region, expected_account, _ = config["connect_instance_arn"].split(":", 5)
    if account != expected_account or os.environ["AWS_REGION"] != region:
        raise RuntimeError("Unexpected AWS account")

    aws("lexv2-models", "wait", "bot-available", botId=bot_id)
    bot = aws("lexv2-models", "describe-bot", botId=bot_id)
    if bot["botName"] != config["bot_name"]:
        raise RuntimeError("Unexpected Lex bot")
    if not bot["dataPrivacy"]["childDirected"]:
        raise RuntimeError("Set child_directed=true in module.lex_bot first")

    # Validate every requested locale before changing any intents.
    q_signatures = {
        locale: q_in_connect_signature(locale)
        for locale in config["locales"]
    }

    for locale in config["locales"]:
        scope = {"botId": bot_id, "botVersion": "DRAFT", "localeId": locale}
        summaries = aws("lexv2-models", "list-intents", **scope)["intentSummaries"]
        intents = {item["intentName"]: item["intentId"] for item in summaries}

        desired = [
            {
                "intentName": "AmazonQinConnect",
                "parentIntentSignature": q_signatures[locale],
                "qInConnectIntentConfiguration": {
                    "qInConnectAssistantConfiguration": {
                        "assistantArn": config["assistant_arn"]
                    }
                },
            },
            {
                "intentName": "FallbackIntent",
                "intentId": "FALLBCKINT",
                "parentIntentSignature": "AMAZON.FallbackIntent",
                "description": "Default intent when no other intent matches",
            },
        ]
        if locale == "pt_BR":
            desired.append({
                "intentName": "TransferToAgent",
                "sampleUtterances": [{"utterance": "transfer my call to agent"}],
            })

        for intent in desired:
            intent_id = intent.pop("intentId", intents.get(intent["intentName"]))
            payload = {
                **scope,
                **intent,
                "dialogCodeHook": {"enabled": False},
                "fulfillmentCodeHook": {"active": True, "enabled": False},
            }
            if intent_id:
                aws("lexv2-models", "update-intent", intentId=intent_id, **payload)
            else:
                aws("lexv2-models", "create-intent", **payload)

        if locale == "fr_CA":
            for name in ("voicemail", "virtualQueue", "repeat"):
                if name in intents:
                    aws("lexv2-models", "delete-intent", **scope, intentId=intents[name])

        # Apply these speech settings only to English (en_US) on this bot.
        # Other languages retain their existing speech settings.
        if (
            config["bot_name"] == "BTSGSD-PROD-US-IT-Support_Agent"
            and locale == "en_US"
        ):
            current = aws("lexv2-models", "describe-bot-locale", **scope)
            settings = {
                key: current[key]
                for key in (
                    "description",
                    "voiceSettings",
                    "unifiedSpeechSettings",
                    "audioFillerSettings",
                    "speechRecognitionSettings",
                    "generativeAISettings",
                )
                if current.get(key) is not None
            }
            aws(
                "lexv2-models", "update-bot-locale",
                **scope,
                **settings,
                nluIntentConfidenceThreshold=current["nluIntentConfidenceThreshold"],
                speechDetectionSensitivity="HighNoiseTolerance",
                speakerDiarizationSettings={"enabled": True},
            )

            deadline = time.monotonic() + 600
            while time.monotonic() < deadline:
                result = aws("lexv2-models", "describe-bot-locale", **scope)
                status = result["botLocaleStatus"]
                if status == "Failed":
                    raise RuntimeError(
                        f"English locale update failed: {result.get('failureReasons', [])}"
                    )
                if status in {"NotBuilt", "Built", "ReadyExpressTesting"}:
                    if (
                        result.get("speechDetectionSensitivity") == "HighNoiseTolerance"
                        and result.get("speakerDiarizationSettings", {}).get("enabled") is True
                    ):
                        break
                time.sleep(5)
            else:
                raise RuntimeError("Timed out applying English speech settings")

        aws("lexv2-models", "build-bot-locale", **scope)
        aws("lexv2-models", "wait", "bot-locale-built", **scope)

    version = aws(
        "lexv2-models", "create-bot-version",
        botId=bot_id,
        description="IT Support: Q in Connect, APAC locales, COPPA enabled",
        botVersionLocaleSpecification={
            locale: {"sourceBotVersion": "DRAFT"}
            for locale in config["locales"]
        },
    )["botVersion"]
    aws(
        "lexv2-models", "wait", "bot-version-available",
        botId=bot_id, botVersion=version,
    )

    aliases = aws("lexv2-models", "list-bot-aliases", botId=bot_id)
    alias_id = next((
        item["botAliasId"]
        for item in aliases["botAliasSummaries"]
        if item["botAliasName"] == config["alias_name"]
    ), None)
    alias_payload = {
        "botId": bot_id,
        "botAliasName": config["alias_name"],
        "botVersion": version,
        "botAliasLocaleSettings": {
            locale: {"enabled": True} for locale in config["locales"]
        },
        "sentimentAnalysisSettings": {"detectSentiment": False},
    }
    if alias_id:
        aws(
            "lexv2-models", "update-bot-alias",
            botAliasId=alias_id, **alias_payload,
        )
    else:
        alias_id = aws(
            "lexv2-models", "create-bot-alias",
            tags={"AmazonConnectEnabled": "True"}, **alias_payload,
        )["botAliasId"]

    aws(
        "lexv2-models", "wait", "bot-alias-available",
        botId=bot_id, botAliasId=alias_id,
    )
    alias_arn = f"arn:{partition}:lex:{region}:{account}:bot-alias/{bot_id}/{alias_id}"
    aws(
        "lexv2-models", "tag-resource",
        resourceARN=alias_arn, tags={"AmazonConnectEnabled": "True"},
    )

    instance_id = config["connect_instance_arn"].rsplit("/", 1)[1]
    statement = {
        "Sid": f"connect-{region}-{instance_id}",
        "Effect": "Allow",
        "Principal": {"Service": "connect.amazonaws.com"},
        "Action": [
            "lex:RecognizeText",
            "lex:StartConversation",
            "lex:RecognizeMessageAsync",
        ],
        "Resource": alias_arn,
        "Condition": {
            "StringEquals": {"AWS:SourceAccount": account},
            "ArnEquals": {"AWS:SourceArn": config["connect_instance_arn"]},
        },
    }

    try:
        existing = aws(
            "lexv2-models", "describe-resource-policy",
            resourceArn=alias_arn,
        )
    except RuntimeError as error:
        if "ResourceNotFoundException" not in str(error):
            raise
        existing = {}

    policy = json.loads(existing["policy"]) if existing.get("policy") else {
        "Version": "2012-10-17", "Statement": []
    }
    statements = policy.get("Statement", [])
    if isinstance(statements, dict):
        statements = [statements]
    policy["Statement"] = [
        item for item in statements if item.get("Sid") != statement["Sid"]
    ] + [statement]

    if existing.get("revisionId"):
        aws(
            "lexv2-models", "update-resource-policy",
            resourceArn=alias_arn, policy=json.dumps(policy),
            expectedRevisionId=existing["revisionId"],
        )
    else:
        aws(
            "lexv2-models", "create-resource-policy",
            resourceArn=alias_arn, policy=json.dumps(policy),
        )

    print(json.dumps({
        "botId": bot_id,
        "botVersion": version,
        "botAliasId": alias_id,
        "botAliasArn": alias_arn,
    }, indent=2))

if __name__ == "__main__":
    main()
