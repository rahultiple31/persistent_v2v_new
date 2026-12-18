import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import unittest
from unittest import mock


SCRIPT = Path(__file__).resolve().parents[1] / "configure_it_support.py"
SPEC = importlib.util.spec_from_file_location("configure_it_support", SCRIPT)
CONFIGURE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(CONFIGURE)

BOT_ID = "RCKELE93XH"
ALIAS_ID = "W64U0WXHCF"
CONFIG = {
    "bot_name": "BTSGSD-DEV-JAPAC-IT-Support_Agent",
    "assistant_arn": "arn:aws:wisdom:us-east-1:123456789012:assistant/bc274e3f-380d-45e7-968f-2d19f92acd74",
    "alias_name": "btsgsd-alias-prod-sso",
    "connect_instance_arn": "arn:aws:connect:us-east-1:123456789012:instance/c227a737-3e4f-4c64-8397-2d37e318801d",
    "locales": ["en_US", "hi_IN", "pt_BR", "es_419"],
}


class FakeAws:
    def __init__(self, existing=False, account="123456789012", child_directed=True,
                 bot_name=CONFIG["bot_name"], fail_operation=None,
                 updated_locale_status="NotBuilt"):
        self.existing = existing
        self.account = account
        self.child_directed = child_directed
        self.bot_name = bot_name
        self.fail_operation = fail_operation
        self.updated_locale_status = updated_locale_status
        self.calls = []
        self.locale_settings = {
            locale: {
                "botLocaleStatus": "Built",
                "nluIntentConfidenceThreshold": 0.40,
                "speechDetectionSensitivity": "Default",
                "speakerDiarizationSettings": {"enabled": False},
            }
            for locale in CONFIG["locales"]
        }
        self.built_in_pages = {
            locale: [{"builtInIntentSummaries": [
                {"intentSignature": "AMAZON.FallbackIntent"},
                {"intentSignature": "AMAZON.QInConnectIntent"},
            ]}]
            for locale in CONFIG["locales"]
        }

    def __call__(self, service, *operation, **payload):
        self.calls.append((service, operation, payload))
        op = operation[0]
        if op == self.fail_operation:
            raise RuntimeError("AccessDeniedException: test failure")
        if service == "sts":
            return {"Account": self.account}
        if op == "wait":
            return {}
        if op == "describe-bot":
            return {
                "botName": self.bot_name,
                "dataPrivacy": {"childDirected": self.child_directed},
            }
        if op == "list-built-in-intents":
            return self.built_in_pages[payload["localeId"]][
                int(payload.get("nextToken", "0"))
            ]
        if op == "list-intents":
            values = [{"intentName": "FallbackIntent", "intentId": "FALLBCKINT"}]
            if self.existing:
                values.append({"intentName": "AmazonQinConnect", "intentId": "EXISTINGQ1"})
                if payload["localeId"] == "pt_BR":
                    values.append({"intentName": "TransferToAgent", "intentId": "EXISTINGT1"})
            return {"intentSummaries": values}
        if op == "describe-bot-locale":
            return dict(self.locale_settings[payload["localeId"]])
        if op == "update-bot-locale":
            self.locale_settings[payload["localeId"]].update(payload)
            self.locale_settings[payload["localeId"]]["botLocaleStatus"] = self.updated_locale_status
            return dict(self.locale_settings[payload["localeId"]])
        if op == "create-bot-version":
            return {"botVersion": "2"}
        if op == "list-bot-aliases":
            return {"botAliasSummaries": [
                {"botAliasName": CONFIG["alias_name"], "botAliasId": ALIAS_ID}
            ] if self.existing else []}
        if op == "create-bot-alias":
            return {"botAliasId": ALIAS_ID}
        if op == "describe-resource-policy":
            if not self.existing:
                raise RuntimeError("ResourceNotFoundException")
            return {
                "revisionId": "revision-1",
                "policy": json.dumps({
                    "Version": "2012-10-17",
                    "Statement": [{"Sid": "ExistingOtherGrant", "Effect": "Allow"}],
                }),
            }
        return {}

    def payloads(self, operation):
        return [payload for _, ops, payload in self.calls if ops[0] == operation]


def fake_lex_api(fake):
    # Locale GET/PUT through the Lex API, recorded as the matching CLI operation.
    def lex_api(method, path, body=None):
        parts = path.strip("/").split("/")
        operation = "describe-bot-locale" if method == "GET" else "update-bot-locale"
        return fake(
            "lexv2-models", operation,
            botId=parts[1], botVersion=parts[3], localeId=parts[5], **(body or {}),
        )
    return lex_api


SPEECH = {
    "speech_model_preference": "Advanced",
    "end_of_turn_confidence_threshold": 0.7,
    "silence_timeout_ms": 1500,
}


class ItSupportConfigurationTests(unittest.TestCase):
    def run_configuration(self, fake, config=None):
        with mock.patch.dict(os.environ, {
            "LEX_BOT_ID": BOT_ID,
            "LEX_CONFIGURATION": json.dumps(CONFIG if config is None else config),
        }), mock.patch.object(CONFIGURE, "aws", fake), \
                mock.patch.object(CONFIGURE, "lex_api", fake_lex_api(fake)), \
                contextlib.redirect_stdout(io.StringIO()):
            CONFIGURE.main()

    def test_speech_recognition_updates_every_locale_and_keeps_other_settings(self):
        fake = FakeAws(existing=True)
        for settings in fake.locale_settings.values():
            settings["speechRecognitionSettings"] = {
                "speechModelPreference": "Standard",
                "keyTermBoosts": [],
                "speechModelConfig": None,
            }
        fake.locale_settings["pt_BR"]["voiceSettings"] = {"voiceId": "Camila", "engine": "neural"}

        self.run_configuration(fake, {**CONFIG, "speech_recognition": SPEECH})

        updates = {payload["localeId"]: payload for payload in fake.payloads("update-bot-locale")}
        self.assertEqual(set(updates), set(CONFIG["locales"]))
        for locale, payload in updates.items():
            self.assertEqual(payload["speechRecognitionSettings"], {
                "speechModelPreference": "Advanced",
                "endOfTurnSettings": {
                    "confidenceThreshold": 0.7,
                    "silenceTimeoutInMilliseconds": 1500,
                },
            })
            self.assertEqual(payload["nluIntentConfidenceThreshold"], 0.40)
            self.assertEqual(payload["speechDetectionSensitivity"], "HighNoiseTolerance")
            self.assertEqual(payload["speakerDiarizationSettings"], {"enabled": True})
        self.assertEqual(updates["pt_BR"]["voiceSettings"], {"voiceId": "Camila", "engine": "neural"})

    def test_speech_recognition_already_set_sends_no_update(self):
        fake = FakeAws(existing=True)
        for settings in fake.locale_settings.values():
            settings["speechRecognitionSettings"] = {
                "speechModelPreference": "Advanced",
                "endOfTurnSettings": {
                    "confidenceThreshold": 0.7,
                    "silenceTimeoutInMilliseconds": 1500,
                },
                "keyTermBoosts": [],
            }
            settings["speechDetectionSensitivity"] = "HighNoiseTolerance"
            settings["speakerDiarizationSettings"] = {"enabled": True}

        self.run_configuration(fake, {**CONFIG, "speech_recognition": SPEECH})

        self.assertEqual(fake.payloads("update-bot-locale"), [])
        self.assertEqual(len(fake.payloads("build-bot-locale")), len(CONFIG["locales"]))

    def test_speech_settings_update_every_locale_and_preserve_other_configuration(self):
        fake = FakeAws(existing=True)
        existing_settings = {
            "description": "Existing English locale",
            "voiceSettings": {"voiceId": "Joanna", "engine": "neural"},
            "speechRecognitionSettings": {"speechModelPreference": "Standard"},
            "generativeAISettings": {
                "runtimeSettings": {"nluImprovement": {"enabled": False}},
            },
        }
        fake.locale_settings["en_US"].update(existing_settings)
        fake.locale_settings["en_US"]["nluIntentConfidenceThreshold"] = 0.65
        fake.locale_settings["en_US"]["localeName"] = "English (US)"

        self.run_configuration(fake)

        updates = {payload["localeId"]: payload for payload in fake.payloads("update-bot-locale")}
        self.assertEqual(set(updates), set(CONFIG["locales"]))
        self.assertEqual(updates["en_US"], {
            "botId": BOT_ID,
            "botVersion": "DRAFT",
            "localeId": "en_US",
            **existing_settings,
            "nluIntentConfidenceThreshold": 0.65,
            "speechDetectionSensitivity": "HighNoiseTolerance",
            "speakerDiarizationSettings": {"enabled": True},
        })
        for locale in ("hi_IN", "pt_BR", "es_419"):
            self.assertEqual(updates[locale], {
                "botId": BOT_ID,
                "botVersion": "DRAFT",
                "localeId": locale,
                "nluIntentConfidenceThreshold": 0.40,
                "speechDetectionSensitivity": "HighNoiseTolerance",
                "speakerDiarizationSettings": {"enabled": True},
            })
        for locale in CONFIG["locales"]:
            update_position = next(
                i for i, (_, op, payload) in enumerate(fake.calls)
                if op[0] == "update-bot-locale" and payload["localeId"] == locale
            )
            build_position = next(
                i for i, (_, op, payload) in enumerate(fake.calls)
                if op[0] == "build-bot-locale" and payload["localeId"] == locale
            )
            self.assertLess(update_position, build_position)

    def test_japac_locales_return_q_response_and_get_speech_settings(self):
        locales = ["en_US", "en_SG", "ja_JP", "zh_CN"]
        self.assertEqual(set(CONFIGURE.IT_SUPPORT_LOCALES), set(locales))
        fake = FakeAws()
        for locale in locales:
            fake.locale_settings[locale] = dict(fake.locale_settings["en_US"])
            fake.built_in_pages[locale] = fake.built_in_pages["en_US"]

        self.run_configuration(fake, {**CONFIG, "locales": locales, "speech_recognition": SPEECH})

        created = fake.payloads("create-intent")
        q_intents = {p["localeId"]: p for p in created if p["intentName"] == "AmazonQinConnect"}
        self.assertEqual(set(q_intents), set(locales))
        self.assertEqual(fake.payloads("delete-intent"), [])
        self.assertEqual({p["intentName"] for p in created}, {"AmazonQinConnect"})
        for payload in q_intents.values():
            response = payload["fulfillmentCodeHook"]["postFulfillmentStatusSpecification"]["successResponse"]
            self.assertEqual(
                response["messageGroups"][0]["message"]["plainTextMessage"]["value"],
                "((x-amz-lex:q-in-connect-response))",
            )
            self.assertEqual(payload["intentClosingSetting"], {"active": False})
        self.assertEqual([p for p in created if p["intentName"] == "TransferToAgent"], [])
        fallbacks = fake.payloads("update-intent")
        self.assertEqual({p["localeId"] for p in fallbacks}, set(locales))
        self.assertTrue(all(p["parentIntentSignature"] == "AMAZON.FallbackIntent" for p in fallbacks))
        self.assertTrue(all(p["intentId"] == "FALLBCKINT" for p in fallbacks))
        updates = {p["localeId"]: p for p in fake.payloads("update-bot-locale")}
        self.assertEqual(set(updates), set(locales))
        for payload in updates.values():
            self.assertEqual(payload["speechDetectionSensitivity"], "HighNoiseTolerance")
            self.assertEqual(payload["speakerDiarizationSettings"], {"enabled": True})
            self.assertEqual(payload["speechRecognitionSettings"]["speechModelPreference"], "Advanced")
        self.assertEqual(set(fake.payloads("create-bot-version")[0]["botVersionLocaleSpecification"]), set(locales))
        self.assertEqual(set(fake.payloads("create-bot-alias")[0]["botAliasLocaleSettings"]), set(locales))

    def test_other_bot_does_not_receive_it_support_speech_settings(self):
        fake = FakeAws(bot_name="OtherITSupportBot")
        self.run_configuration(fake, {**CONFIG, "bot_name": fake.bot_name})
        self.assertEqual(fake.payloads("update-bot-locale"), [])
        self.assertEqual(fake.payloads("describe-bot-locale"), [])

    def test_french_canadian_cutover_updates_intents_and_excludes_hindi(self):
        fake = FakeAws(existing=True)
        fake.locale_settings["fr_CA"] = dict(fake.locale_settings["pt_BR"])
        fake.built_in_pages["fr_CA"] = fake.built_in_pages["pt_BR"]
        original_aws = fake.__call__

        def aws(service, *operation, **payload):
            result = original_aws(service, *operation, **payload)
            if operation == ("list-intents",):
                result["intentSummaries"].extend(
                    {"intentName": name, "intentId": name.upper()}
                    for name in ("voicemail", "virtualQueue", "repeat")
                )
            return result

        locales = ["en_US", "fr_CA", "pt_BR", "es_419"]
        self.run_configuration(aws, {**CONFIG, "locales": locales})

        deletes = fake.payloads("delete-intent")
        self.assertEqual(
            {request["intentId"] for request in deletes},
            {"VOICEMAIL", "VIRTUALQUEUE", "REPEAT"},
        )
        self.assertEqual({request["localeId"] for request in deletes}, {"fr_CA"})
        french_q = next(
            request for request in fake.payloads("update-intent")
            if request["localeId"] == "fr_CA" and request["intentName"] == "AmazonQinConnect"
        )
        self.assertIn("postFulfillmentStatusSpecification", french_q["fulfillmentCodeHook"])
        self.assertEqual(set(fake.payloads("create-bot-version")[0]["botVersionLocaleSpecification"]), set(locales))
        self.assertEqual(set(fake.payloads("update-bot-alias")[0]["botAliasLocaleSettings"]), set(locales))

    def test_failed_speech_update_does_not_build_or_publish(self):
        for fake in (
            FakeAws(fail_operation="update-bot-locale"),
            FakeAws(updated_locale_status="Failed"),
        ):
            with self.subTest(operation=fake.fail_operation, status=fake.updated_locale_status):
                with self.assertRaises(RuntimeError):
                    self.run_configuration(fake)
                self.assertEqual(fake.payloads("build-bot-locale"), [])
                self.assertEqual(fake.payloads("create-bot-version"), [])
                self.assertEqual(fake.payloads("update-bot-alias"), [])
                self.assertEqual(fake.payloads("create-bot-alias"), [])

    def test_speech_update_timeout_does_not_build_or_publish(self):
        fake = FakeAws(updated_locale_status="Processing")
        with mock.patch.object(CONFIGURE.time, "monotonic", side_effect=[0, 0, 601]), \
                mock.patch.object(CONFIGURE.time, "sleep") as sleep:
            with self.assertRaisesRegex(RuntimeError, "Timed out applying en_US speech settings"):
                self.run_configuration(fake)
        sleep.assert_called_once_with(5)
        self.assertEqual(fake.payloads("build-bot-locale"), [])
        self.assertEqual(fake.payloads("create-bot-version"), [])
        self.assertEqual(fake.payloads("update-bot-alias"), [])
        self.assertEqual(fake.payloads("create-bot-alias"), [])

    def test_creates_requested_intents_and_builds_before_publishing(self):
        fake = FakeAws()
        self.run_configuration(fake)
        created = fake.payloads("create-intent")
        q_intents = [p for p in created if p["intentName"] == "AmazonQinConnect"]
        self.assertEqual({p["localeId"] for p in q_intents}, set(CONFIG["locales"]))
        for intent in q_intents:
            self.assertEqual(intent["parentIntentSignature"], "AMAZON.QInConnectIntent")
            self.assertEqual(intent["qInConnectIntentConfiguration"]["qInConnectAssistantConfiguration"]["assistantArn"], CONFIG["assistant_arn"])
            self.assertEqual(intent["fulfillmentCodeHook"], {"active": True, "enabled": False})
        transfers = [p for p in created if p["intentName"] == "TransferToAgent"]
        self.assertEqual(len(transfers), 1)
        self.assertEqual(transfers[0]["localeId"], "pt_BR")
        self.assertEqual(transfers[0]["sampleUtterances"], [{"utterance": "transfer my call to agent"}])
        fallbacks = fake.payloads("update-intent")
        self.assertEqual(len(fallbacks), 4)
        self.assertTrue(all(p["intentId"] == "FALLBCKINT" for p in fallbacks))
        version_position = next(i for i, (_, op, _) in enumerate(fake.calls) if op[0] == "create-bot-version")
        built = [p["localeId"] for _, op, p in fake.calls[:version_position] if op == ("wait", "bot-locale-built")]
        self.assertEqual(set(built), set(CONFIG["locales"]))
        self.assertEqual(set(fake.payloads("create-bot-version")[0]["botVersionLocaleSpecification"]), set(CONFIG["locales"]))
        alias = fake.payloads("create-bot-alias")[0]
        self.assertEqual(alias["sentimentAnalysisSettings"], {"detectSentiment": False})
        self.assertEqual(alias["tags"], {"AmazonConnectEnabled": "True"})
        self.assertEqual(set(alias["botAliasLocaleSettings"]), set(CONFIG["locales"]))
        self.assertNotIn("conversationLogSettings", alias)
        first_intent_change = next(
            i for i, (_, op, _) in enumerate(fake.calls)
            if op[0] in ("create-intent", "update-intent")
        )
        checked_locales = [
            payload["localeId"] for _, op, payload in fake.calls[:first_intent_change]
            if op[0] == "list-built-in-intents"
        ]
        self.assertEqual(checked_locales, CONFIG["locales"])

    def test_plan_checks_q_support_in_target_region_without_mutations(self):
        fake = FakeAws()
        locales = ["en_US", "en_SG", "ja_JP", "zh_CN"]
        query = {"region": "ap-southeast-1", "locales": json.dumps(locales)}
        for locale in locales:
            fake.built_in_pages[locale] = fake.built_in_pages["en_US"]
        with mock.patch.object(CONFIGURE, "aws", fake):
            self.assertEqual(CONFIGURE.check_locales(query), {
                locale: "AMAZON.QInConnectIntent" for locale in locales
            })
            fake.built_in_pages["en_SG"] = [{"builtInIntentSummaries": []}]
            with self.assertRaisesRegex(RuntimeError, "en_SG in ap-southeast-1"):
                CONFIGURE.check_locales(query)
        for _, operation, request in fake.calls:
            self.assertEqual(operation, ("list-built-in-intents",))
            self.assertEqual(request["region"], query["region"])

    def test_builtin_lookup_follows_pagination(self):
        fake = FakeAws()
        fake.built_in_pages["en_US"] = [
            {
                "builtInIntentSummaries": [{"intentSignature": "AMAZON.FallbackIntent"}],
                "nextToken": "1",
            },
            {"builtInIntentSummaries": [{"intentSignature": "AMAZON.QInConnectIntent"}]},
        ]
        self.run_configuration(fake)
        requests = [p for p in fake.payloads("list-built-in-intents") if p["localeId"] == "en_US"]
        self.assertEqual(requests, [
            {"localeId": "en_US", "region": CONFIGURE.REGION},
            {"localeId": "en_US", "region": CONFIGURE.REGION, "nextToken": "1"},
        ])
        q_intent = next(
            p for p in fake.payloads("create-intent")
            if p["intentName"] == "AmazonQinConnect" and p["localeId"] == "en_US"
        )
        self.assertEqual(q_intent["parentIntentSignature"], "AMAZON.QInConnectIntent")

    def test_updates_preserve_exact_signature_returned_for_each_locale(self):
        fake = FakeAws(existing=True)
        signatures = {
            "en_US": "AMAZON.QInConnectIntent",
            "hi_IN": "AMAZON.QinConnectIntent",
            "pt_BR": "AMAZON.QInConnectIntent",
            "es_419": "AMAZON.QinConnectIntent",
        }
        for locale, signature in signatures.items():
            fake.built_in_pages[locale] = [{
                "builtInIntentSummaries": [{"intentSignature": signature}],
            }]
        self.run_configuration(fake)
        updated = {
            p["localeId"]: p["parentIntentSignature"]
            for p in fake.payloads("update-intent")
            if p["intentName"] == "AmazonQinConnect"
        }
        self.assertEqual(updated, signatures)

    def test_missing_builtin_in_last_locale_stops_before_any_intent_changes(self):
        fake = FakeAws(existing=True)
        fake.built_in_pages["es_419"] = [{
            "builtInIntentSummaries": [{"intentSignature": "AMAZON.QnAIntent"}],
        }]
        with self.assertRaisesRegex(RuntimeError, f"locale es_419 in {CONFIGURE.REGION}"):
            self.run_configuration(fake)
        for operation in ("create-intent", "update-intent", "build-bot-locale",
                          "create-bot-version", "update-bot-alias"):
            self.assertEqual(fake.payloads(operation), [])

    def test_builtin_lookup_access_denied_stops_before_intent_changes(self):
        fake = FakeAws(fail_operation="list-built-in-intents")
        with self.assertRaisesRegex(RuntimeError, "AccessDeniedException"):
            self.run_configuration(fake)
        self.assertEqual(fake.payloads("create-intent"), [])
        self.assertEqual(fake.payloads("update-intent"), [])

    def test_updates_existing_intents_alias_and_preserves_other_policy_grants(self):
        fake = FakeAws(existing=True)
        self.run_configuration(fake)
        self.assertEqual(fake.payloads("create-intent"), [])
        self.assertEqual(len(fake.payloads("update-intent")), 9)
        self.assertEqual(fake.payloads("create-bot-alias"), [])
        self.assertEqual(fake.payloads("update-bot-alias")[0]["botAliasId"], ALIAS_ID)
        update = fake.payloads("update-resource-policy")[0]
        self.assertEqual(update["expectedRevisionId"], "revision-1")
        statements = json.loads(update["policy"])["Statement"]
        self.assertEqual(statements[0]["Sid"], "ExistingOtherGrant")
        grant = statements[1]
        self.assertEqual(grant["Resource"], f"arn:aws:lex:{CONFIGURE.REGION}:123456789012:bot-alias/{BOT_ID}/{ALIAS_ID}")
        self.assertEqual(grant["Condition"]["ArnEquals"]["AWS:SourceArn"], CONFIG["connect_instance_arn"])
        self.assertEqual(grant["Action"], ["lex:RecognizeText", "lex:StartConversation", "lex:RecognizeMessageAsync"])

    def test_rejects_incorrect_account_bot_or_coppa_before_updating_intents(self):
        for fake in [FakeAws(account="000000000000"), FakeAws(bot_name="AnotherBot"), FakeAws(child_directed=False)]:
            with self.subTest(account=fake.account, bot=fake.bot_name, coppa=fake.child_directed):
                with self.assertRaises(RuntimeError):
                    self.run_configuration(fake)
                self.assertEqual(fake.payloads("create-intent"), [])
                self.assertEqual(fake.payloads("update-intent"), [])

    def test_failed_build_does_not_publish_version_or_update_alias(self):
        fake = FakeAws(fail_operation="build-bot-locale")
        with self.assertRaisesRegex(RuntimeError, "AccessDeniedException"):
            self.run_configuration(fake)
        self.assertEqual(fake.payloads("create-bot-version"), [])
        self.assertEqual(fake.payloads("update-bot-alias"), [])

    def test_policy_access_denied_is_not_treated_as_missing_policy(self):
        fake = FakeAws(existing=True, fail_operation="describe-resource-policy")
        with self.assertRaisesRegex(RuntimeError, "AccessDeniedException"):
            self.run_configuration(fake)
        self.assertEqual(fake.payloads("create-resource-policy"), [])


if __name__ == "__main__":
    unittest.main()
