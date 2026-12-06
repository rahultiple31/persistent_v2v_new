"""Read the alias created by the IT Support bot provisioner."""

import json
import sys
from functools import partial

from lex_cli import aws, list_items


def resolve_alias(query):
    region = query["region"]
    account_id = query["account_id"]
    bot_id = query["bot_id"]
    alias_name = query["alias_name"]
    lex = partial(aws, region, "lexv2-models")

    aliases = [
        alias["botAliasId"]
        for alias in list_items(lex, "list-bot-aliases", "botAliasSummaries", botId=bot_id)
        if alias["botAliasName"] == alias_name
    ]
    if len(aliases) != 1:
        raise ValueError(f"Expected one alias named {alias_name} on Lex bot {bot_id}, found {len(aliases)}.")

    return {"alias_arn": f"arn:aws:lex:{region}:{account_id}:bot-alias/{bot_id}/{aliases[0]}"}


if __name__ == "__main__":
    try:
        print(json.dumps(resolve_alias(json.load(sys.stdin))))
    except (KeyError, OSError, RuntimeError, ValueError) as error:
        sys.exit(str(error))
