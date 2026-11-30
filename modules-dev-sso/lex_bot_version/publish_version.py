# Requires Python 3 and AWS CLI v2. Publishes a numbered Lex V2 bot version
# and enables the locale on an existing alias when configured.

import json
import os
import subprocess
from functools import partial


def aws(region, service, *operation, **request):
    command = [
        "aws", service, *operation, "--region", region,
        "--output", "json", "--no-cli-pager", "--no-cli-auto-prompt",
    ]
    if request:
        command.extend(["--cli-input-json", json.dumps(request)])

    result = subprocess.run(command, capture_output=True, encoding="utf-8")
    if result.returncode:
        raise RuntimeError(result.stderr.strip())
    return json.loads(result.stdout) if result.stdout.strip() else {}


def list_items(lex, operation, key, **request):
    while True:
        page = lex(operation, "--no-paginate", **request)
        yield from page[key]
        if not page.get("nextToken"):
            return
        request["nextToken"] = page["nextToken"]


def publish_version(lex, bot_id, locale_id, alias_version=None):
    draft = lex("describe-bot-locale", botId=bot_id, botVersion="DRAFT", localeId=locale_id)
    if draft["botLocaleStatus"] != "Built":
        raise RuntimeError(f"The DRAFT {locale_id} locale must be built before publishing.")

    build_time = draft.get("lastBuildSubmittedDateTime")
    description = f"Publish {locale_id} from DRAFT"
    if build_time is not None:
        description += f" (build submitted {build_time})"

    versions = list(list_items(lex, "list-bot-versions", "botVersionSummaries", botId=bot_id))
    if alias_version is not None:
        # An alias already on this French build can keep its current version.
        if build_time is not None and any(
            item["botVersion"] == alias_version
            and item.get("botStatus") == "Available"
            and (item.get("description") or "").split("; ", 1)[0] == description
            for item in versions
        ):
            return alias_version
        description += f"; other locales from version {alias_version}"

    previous = max(
        (
            version for version in versions
            if version["botVersion"].isdecimal()
            and version.get("botStatus") not in {"Failed", "Deleting"}
        ),
        key=lambda version: int(version["botVersion"]),
        default=None,
    )

    if previous is not None and previous.get("botStatus") != "Inactive":
        previous_version = previous["botVersion"]
        if previous.get("botStatus") != "Available":
            lex("wait", "bot-version-available", botId=bot_id, botVersion=previous_version)
        # A retry can resume a publication accepted before a previous run stopped.
        if build_time is not None and previous.get("description") == description:
            return previous_version

    locale_sources = {}
    base_version = alias_version or (previous or {}).get("botVersion")
    if base_version is not None:
        locales = list_items(
            lex, "list-bot-locales", "botLocaleSummaries",
            botId=bot_id, botVersion=base_version,
        )
        locale_sources.update({
            locale["localeId"]: {"sourceBotVersion": base_version}
            for locale in locales
        })

    locale_sources[locale_id] = {"sourceBotVersion": "DRAFT"}
    version = lex(
        "create-bot-version",
        botId=bot_id,
        description=description,
        botVersionLocaleSpecification=locale_sources,
    )["botVersion"]
    lex("wait", "bot-version-available", botId=bot_id, botVersion=version)
    return version


def publish_for_alias(lex, bot_id, alias_id, locale_id, needs_lambda):
    scope = {"botId": bot_id, "botAliasId": alias_id}
    alias = lex("describe-bot-alias", **scope)
    if alias["botAliasStatus"] == "Creating":
        lex("wait", "bot-alias-available", **scope)
        alias = lex("describe-bot-alias", **scope)

    alias_version = alias["botVersion"]
    if not alias_version.isdecimal():
        raise RuntimeError(f"Alias {alias_id} must point to a numbered bot version.")

    current_locales = alias.get("botAliasLocaleSettings") or {}
    locale_settings = {**current_locales.get(locale_id, {}), "enabled": True}
    if needs_lambda and not locale_settings.get("codeHookSpecification"):
        code_hook = current_locales.get("en_US", {}).get("codeHookSpecification")
        if not code_hook:
            raise RuntimeError(f"Alias {alias_id} has no Lambda hook for {locale_id} or en_US.")
        locale_settings["codeHookSpecification"] = code_hook

    version = publish_version(lex, bot_id, locale_id, alias_version)
    if version != alias_version or locale_settings != current_locales.get(locale_id):
        settings = {
            key: alias[key]
            for key in ("description", "conversationLogSettings", "sentimentAnalysisSettings")
            if alias.get(key) is not None
        }
        lex(
            "update-bot-alias", **scope, **settings,
            botAliasName=alias["botAliasName"],
            botVersion=version,
            botAliasLocaleSettings={**current_locales, locale_id: locale_settings},
        )
        lex("wait", "bot-alias-available", **scope)
        updated = lex("describe-bot-alias", **scope)
        if (
            updated["botVersion"] != version
            or updated.get("botAliasLocaleSettings", {}).get(locale_id) != locale_settings
        ):
            raise RuntimeError(f"Alias {alias_id} did not activate {locale_id} on version {version}.")

    return version, alias["botAliasName"]


def main():
    config = json.loads(os.environ["LEX_CONFIGURATION"])
    bot_id = config["bot_id"]
    bot_name = config["bot_name"]
    locale_id = config["locale_id"]
    lex = partial(aws, config["region"], "lexv2-models")
    identity = aws(config["region"], "sts", "get-caller-identity")
    if identity["Account"] != config["account_id"]:
        raise RuntimeError("Unexpected AWS account.")
    if lex("describe-bot", botId=bot_id)["botName"] != bot_name:
        raise RuntimeError("Unexpected Lex bot.")

    alias_id = config.get("alias_id")
    if alias_id:
        intent_hooks = config.get("intent_hooks") or {}
        version, alias_name = publish_for_alias(
            lex, bot_id, alias_id, locale_id, needs_lambda=intent_hooks.get("dialog_enabled", False)
        )
        print(f"{bot_name} ({bot_id}) version {version} is available with {locale_id} on {alias_name}.")
    else:
        version = publish_version(lex, bot_id, locale_id)
        print(f"{bot_name} ({bot_id}) version {version} is available with {locale_id}.")


if __name__ == "__main__":
    main()
