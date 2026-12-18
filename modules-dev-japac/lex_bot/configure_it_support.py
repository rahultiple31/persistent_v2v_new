# modules-dev-japac/lex_bot/configure_it_support.py
# Requires Python 3 and AWS CLI v2 supporting qInConnectIntentConfiguration,
# speechDetectionSensitivity and speakerDiarizationSettings.
# The deployment identity also needs lex:ListBuiltInIntents,
# lex:DescribeBotLocale and lex:UpdateBotLocale.
#
# Locale speech settings go through the Lex API directly (lex_api), signed
# with the AWS CLI's own credentials (aws configure export-credentials, AWS CLI
# 2.9 or later): the AWS CLI model (2.43.7) has no
# speechRecognitionSettings.endOfTurnSettings, so it can neither send nor keep
# them. Read-only check (prints the speech settings, changes nothing):
#   python3 configure_it_support.py --show <bot-id> [locale ...]
import datetime
import hashlib
import hmac
import json
import os
import random
import subprocess
import sys
import time
import urllib.error
import urllib.request

# Region of the bot (and of the Connect instance). it_support.tf sets
# AWS_REGION to the provider region; us-east-1 only when it is not set.
REGION = os.environ.get("AWS_REGION") or "us-east-1"
LEX_HOST = f"models-v2-lex.{REGION}.amazonaws.com"

# Locale settings UpdateBotLocale replaces; each is sent back as read.
LOCALE_SETTING_KEYS = (
    "description",
    "voiceSettings",
    "unifiedSpeechSettings",
    "audioFillerSettings",
    "speechRecognitionSettings",
    "generativeAISettings",
    "speechDetectionSensitivity",
    "speakerDiarizationSettings",
    "customInferenceConfiguration",
)

IT_SUPPORT_LOCALES = ("en_US", "en_SG", "ja_JP", "zh_CN")
IT_SUPPORT_BOT_NAME = "BTSGSD-DEV-JAPAC-IT-Support_Agent"

# Lex runs at most 5 bot locale builds at a time per account (quota
# bot-locale-builds-per-account), shared with the other bots of layer 6 that
# build in parallel. A build refused for that quota, or a throttled call, waits
# and is sent again (a refused call did not run).
AWS_RETRY_SECONDS = 45 * 60


def aws_retryable(operation, error):
    if "(ThrottlingException)" in error or "(TooManyRequestsException)" in error:
        return True
    return operation[:1] == ("build-bot-locale",) and "(ServiceQuotaExceededException)" in error


def aws(service, *operation, region=REGION, **payload):
    command = [
        "aws", service, *operation,
        "--region", region, "--output", "json", "--no-cli-pager",
        "--cli-input-json", json.dumps(payload),
    ]
    deadline = time.monotonic() + AWS_RETRY_SECONDS
    delay = 15
    while True:
        result = subprocess.run(command, text=True, capture_output=True)
        if not result.returncode:
            return json.loads(result.stdout) if result.stdout.strip() else {}
        error = result.stderr.strip()
        if not aws_retryable(operation, error) or time.monotonic() >= deadline:
            raise RuntimeError(error)
        wait = delay + random.uniform(0, delay)
        print(
            f"{service} {' '.join(operation)}: Lex limit reached "
            f"({payload.get('localeId', '')}); retrying in {wait:.0f}s",
            file=sys.stderr, flush=True,
        )
        time.sleep(wait)
        delay = min(delay * 2, 120)


def credentials():
    # Same credentials as the aws command (web identity, keys or profile).
    result = subprocess.run(
        ["aws", "configure", "export-credentials", "--format", "process"],
        text=True, capture_output=True,
    )
    if result.returncode:
        raise RuntimeError(
            "aws configure export-credentials failed (AWS CLI 2.9 or later needed): "
            + result.stderr.strip()
        )
    return json.loads(result.stdout)


def _hmac(key, text):
    return hmac.new(key, text.encode(), hashlib.sha256).digest()


def lex_api(method, path, body=None):
    # Signature Version 4 request to the Lex V2 model API (signing name "lex").
    creds = credentials()
    payload = b"" if body is None else json.dumps(body).encode()
    payload_hash = hashlib.sha256(payload).hexdigest()
    amz_date = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    date = amz_date[:8]

    headers = {
        "host": LEX_HOST,
        "x-amz-content-sha256": payload_hash,
        "x-amz-date": amz_date,
    }
    if body is not None:
        headers["content-type"] = "application/json"
    if creds.get("SessionToken"):
        headers["x-amz-security-token"] = creds["SessionToken"]

    signed_headers = ";".join(sorted(headers))
    canonical_request = "\n".join([
        method,
        path,
        "",
        "".join(f"{name}:{headers[name]}\n" for name in sorted(headers)),
        signed_headers,
        payload_hash,
    ])
    scope = f"{date}/{REGION}/lex/aws4_request"
    string_to_sign = "\n".join([
        "AWS4-HMAC-SHA256",
        amz_date,
        scope,
        hashlib.sha256(canonical_request.encode()).hexdigest(),
    ])
    key = _hmac(("AWS4" + creds["SecretAccessKey"]).encode(), date)
    for part in (REGION, "lex", "aws4_request"):
        key = _hmac(key, part)
    signature = hmac.new(key, string_to_sign.encode(), hashlib.sha256).hexdigest()
    headers["authorization"] = (
        f"AWS4-HMAC-SHA256 Credential={creds['AccessKeyId']}/{scope}, "
        f"SignedHeaders={signed_headers}, Signature={signature}"
    )

    request = urllib.request.Request(
        f"https://{LEX_HOST}{path}",
        data=payload if body is not None else None,
        method=method,
        headers=headers,
    )
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            text = response.read().decode()
    except urllib.error.HTTPError as error:
        raise RuntimeError(
            f"Lex {method} {path} failed: HTTP {error.code} {error.read().decode()}"
        ) from None
    return json.loads(text) if text.strip() else {}


def locale_path(bot_id, locale):
    return f"/bots/{bot_id}/botversions/DRAFT/botlocales/{locale}/"


def clean(value):
    # Drop nulls and empty lists from a describe result before sending it back.
    if isinstance(value, dict):
        return {
            key: clean(item) for key, item in value.items()
            if item is not None and item != []
        }
    return value


def desired_locale_settings(config, locale, current):
    # Current locale settings with this module's speech settings applied.
    settings = {
        key: clean(current[key])
        for key in LOCALE_SETTING_KEYS
        if current.get(key) is not None
    }

    speech = config.get("speech_recognition")
    if speech:
        recognition = dict(settings.get("speechRecognitionSettings", {}))
        recognition["speechModelPreference"] = speech["speech_model_preference"]
        recognition["endOfTurnSettings"] = {
            "confidenceThreshold": speech["end_of_turn_confidence_threshold"],
            "silenceTimeoutInMilliseconds": int(speech["silence_timeout_ms"]),
        }
        settings["speechRecognitionSettings"] = recognition

    # Every locale of this bot; other bots keep their own.
    if config["bot_name"] == IT_SUPPORT_BOT_NAME:
        settings["speechDetectionSensitivity"] = "HighNoiseTolerance"
        settings["speakerDiarizationSettings"] = {"enabled": True}

    return settings


def matches(desired, current):
    # True when every desired value is already set (current may hold more).
    if isinstance(desired, dict):
        return isinstance(current, dict) and all(
            matches(value, current.get(key)) for key, value in desired.items()
        )
    return desired == current


def apply_locale_settings(config, bot_id, locale):
    path = locale_path(bot_id, locale)
    current = lex_api("GET", path)
    desired = desired_locale_settings(config, locale, current)
    if matches(desired, current):
        print(f"{locale}: speech settings already set")
        return

    lex_api("PUT", path, {
        **desired,
        "nluIntentConfidenceThreshold": current["nluIntentConfidenceThreshold"],
    })

    deadline = time.monotonic() + 600
    while time.monotonic() < deadline:
        result = lex_api("GET", path)
        status = result["botLocaleStatus"]
        if status == "Failed":
            raise RuntimeError(
                f"{locale} locale update failed: {result.get('failureReasons', [])}"
            )
        if status in {"NotBuilt", "Built", "ReadyExpressTesting"} and matches(desired, result):
            print(f"{locale}: speech settings updated")
            return
        time.sleep(5)
    raise RuntimeError(f"Timed out applying {locale} speech settings")


def show(bot_id, locales):
    for locale in locales:
        current = lex_api("GET", locale_path(bot_id, locale))
        print(json.dumps({
            "localeId": locale,
            "botLocaleStatus": current.get("botLocaleStatus"),
            "speechRecognitionSettings": current.get("speechRecognitionSettings"),
            "speechDetectionSensitivity": current.get("speechDetectionSensitivity"),
            "speakerDiarizationSettings": current.get("speakerDiarizationSettings"),
        }, indent=1))


def q_in_connect_signature(locale, region=REGION):
    request = {"localeId": locale}

    while True:
        response = aws("lexv2-models", "list-built-in-intents", region=region, **request)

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
        f"for locale {locale} in {region}. "
        "Confirm its availability before creating the intent."
    )


def check_locales(query):
    """Return the supported Q signatures for Terraform without changing the bot."""
    return {
        locale: q_in_connect_signature(locale, query["region"])
        for locale in json.loads(query["locales"])
    }


def main():
    bot_id = os.environ["LEX_BOT_ID"]
    config = json.loads(os.environ["LEX_CONFIGURATION"])
    account = aws("sts", "get-caller-identity")["Account"]
    connect_account = config["connect_instance_arn"].split(":")[4]
    assistant_account = config["assistant_arn"].split(":")[4]
    if account != connect_account or account != assistant_account:
        raise RuntimeError("AWS CLI account must match the production Connect instance and assistant")

    aws("lexv2-models", "wait", "bot-available", botId=bot_id)
    bot = aws("lexv2-models", "describe-bot", botId=bot_id)
    if bot["botName"] != config["bot_name"]:
        raise RuntimeError("Unexpected Lex bot")
    if not bot["dataPrivacy"]["childDirected"]:
        raise RuntimeError("Set child_directed=true in module.lex_bot first")

    # Validate again at apply time in case service availability changed after plan.
    japac_it_support = set(config["locales"]) == set(IT_SUPPORT_LOCALES)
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
            if (japac_it_support or locale == "fr_CA") and intent["intentName"] == "AmazonQinConnect":
                payload["fulfillmentCodeHook"]["postFulfillmentStatusSpecification"] = {
                    "successResponse": {
                        "messageGroups": [{"message": {"plainTextMessage": {
                            "value": "((x-amz-lex:q-in-connect-response))"
                        }}}],
                    },
                }
                payload["intentClosingSetting"] = {"active": False}
            if intent_id:
                aws("lexv2-models", "update-intent", intentId=intent_id, **payload)
            else:
                aws("lexv2-models", "create-intent", **payload)

        # Legacy French Canadian cleanup never applies to JAPAC locales.
        if locale == "fr_CA":
            for name in ("voicemail", "virtualQueue", "repeat"):
                if name in intents:
                    aws("lexv2-models", "delete-intent", **scope, intentId=intents[name])

        # Speech settings: speech_recognition on every locale, plus noise
        # tolerance and speaker diarization on every locale of this bot.
        # All other locale settings are sent back as read.
        if config.get("speech_recognition") or config["bot_name"] == IT_SUPPORT_BOT_NAME:
            apply_locale_settings(config, bot_id, locale)

        aws("lexv2-models", "build-bot-locale", **scope)
        aws("lexv2-models", "wait", "bot-locale-built", **scope)

    version = aws(
        "lexv2-models", "create-bot-version",
        botId=bot_id,
        description="IT Support: Q in Connect, COPPA enabled",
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
    # UpdateBotAlias replaces the whole alias configuration: without this
    # block every run would remove the alias's conversation logs.
    log_group_arn = config.get("text_log_group_arn")
    if log_group_arn:
        if log_group_arn.endswith(":*"):
            log_group_arn = log_group_arn[:-2]
        alias_payload["conversationLogSettings"] = {
            "textLogSettings": [{
                "enabled": True,
                "destination": {"cloudWatch": {
                    "cloudWatchLogGroupArn": log_group_arn,
                    "logPrefix": config["alias_name"],
                }},
            }],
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
    alias_arn = f"arn:aws:lex:{REGION}:{account}:bot-alias/{bot_id}/{alias_id}"
    aws(
        "lexv2-models", "tag-resource",
        resourceARN=alias_arn, tags={"AmazonConnectEnabled": "True"},
    )

    instance_id = config["connect_instance_arn"].rsplit("/", 1)[1]
    statement = {
        "Sid": f"connect-{REGION}-{instance_id}",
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
    if sys.argv[1:] == ["--check-locales"]:
        print(json.dumps(check_locales(json.load(sys.stdin))))
    elif len(sys.argv) > 2 and sys.argv[1] == "--show":
        show(sys.argv[2], sys.argv[3:] or IT_SUPPORT_LOCALES)
    else:
        main()
