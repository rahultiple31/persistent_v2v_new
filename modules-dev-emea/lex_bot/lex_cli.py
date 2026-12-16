"""AWS CLI calls for production Lex locale configuration."""

import json
import subprocess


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
