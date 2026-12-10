"""Remove an unused DRAFT locale from an existing Lex V2 bot."""

import json
import os
import time
from functools import partial

from publish_version import aws, list_items


def call_if_present(lex, operation, **request):
    try:
        return lex(operation, **request)
    except RuntimeError as error:
        if "ResourceNotFoundException" not in str(error):
            raise
        return None


def check_aliases(lex, bot_id, locale_id, test_alias_arn):
    for summary in list_items(lex, "list-bot-aliases", "botAliasSummaries", botId=bot_id):
        alias_id = summary["botAliasId"]
        if alias_id == "TSTALIASID":
            continue
        alias = lex("describe-bot-alias", botId=bot_id, botAliasId=alias_id)
        locale_settings = (alias.get("botAliasLocaleSettings") or {}).get(locale_id, {})
        enabled = locale_settings.get("enabled")
        # Check the alias's version when it has no explicit setting for this locale.
        if enabled is True or (
            enabled is None
            and call_if_present(
                lex, "describe-bot-locale",
                botId=bot_id, botVersion=alias["botVersion"], localeId=locale_id,
            ) is not None
        ):
            raise RuntimeError(f"Alias {alias['botAliasName']} can use {locale_id}.")

    # Connect grants invocation access through the test alias's resource policy.
    policy = call_if_present(lex, "describe-resource-policy", resourceArn=test_alias_arn)
    if policy is not None:
        statements = json.loads(policy["policy"]).get("Statement", [])
        if isinstance(statements, dict):
            statements = [statements]
        for statement in statements:
            principal = statement.get("Principal", {})
            services = principal.get("Service", []) if isinstance(principal, dict) else []
            if isinstance(services, str):
                services = [services]
            if statement["Effect"] == "Allow" and (
                principal == "*" or "connect.amazonaws.com" in services or "*" in services
            ):
                raise RuntimeError("Amazon Connect can invoke this bot's TestBotAlias.")


def main():
    config = json.loads(os.environ["LEX_CONFIGURATION"])
    region = config["region"]
    bot_id = config["bot_id"]
    bot_name = config["bot_name"]
    locale_id = config["locale_id"]
    lex = partial(aws, region, "lexv2-models")
    identity = aws(region, "sts", "get-caller-identity")
    if identity["Account"] != config["account_id"]:
        raise RuntimeError("Unexpected AWS account.")
    if lex("describe-bot", botId=bot_id)["botName"] != bot_name:
        raise RuntimeError("Unexpected Lex bot.")

    scope = {"botId": bot_id, "botVersion": "DRAFT", "localeId": locale_id}
    locale = call_if_present(lex, "describe-bot-locale", **scope)
    if locale is None:
        print(f"{bot_name} DRAFT already has no {locale_id} locale.")
        return
    if locale["botLocaleStatus"] != "Deleting":
        partition = identity["Arn"].split(":")[1]
        test_alias_arn = f"arn:{partition}:lex:{region}:{identity['Account']}:bot-alias/{bot_id}/TSTALIASID"
        check_aliases(lex, bot_id, locale_id, test_alias_arn)
        call_if_present(lex, "delete-bot-locale", **scope)

    for _ in range(60):
        if call_if_present(lex, "describe-bot-locale", **scope) is None:
            print(f"Deleted {locale_id} from {bot_name} DRAFT.")
            return
        time.sleep(5)
    raise RuntimeError(f"Timed out waiting for {locale_id} deletion from {bot_name} DRAFT.")


if __name__ == "__main__":
    main()
