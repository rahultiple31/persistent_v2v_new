"""AWS CLI calls for production Lex locale configuration."""

import json
import random
import subprocess
import sys
import time

# Lex runs at most 5 bot locale builds at a time per account (quota
# bot-locale-builds-per-account). Layer 6 starts more than that at once (each
# EMEA bot builds its 7 locales in parallel, and the bots run in parallel
# jobs), so a build refused for that quota waits for a free slot and is sent
# again. Throttled calls are retried the same way. A refused call did not run,
# so sending it again is safe.
RETRY_SECONDS = 45 * 60
FIRST_DELAY_SECONDS = 15
MAX_DELAY_SECONDS = 120


def retryable(operation, error):
    if "(ThrottlingException)" in error or "(TooManyRequestsException)" in error:
        return True
    return operation[:1] == ("build-bot-locale",) and "(ServiceQuotaExceededException)" in error


def aws(region, service, *operation, **request):
    command = [
        "aws", service, *operation, "--region", region,
        "--output", "json", "--no-cli-pager", "--no-cli-auto-prompt",
    ]
    if request:
        command.extend(["--cli-input-json", json.dumps(request)])

    deadline = time.monotonic() + RETRY_SECONDS
    delay = FIRST_DELAY_SECONDS
    while True:
        result = subprocess.run(command, capture_output=True, encoding="utf-8")
        if not result.returncode:
            return json.loads(result.stdout) if result.stdout.strip() else {}
        error = result.stderr.strip()
        if not retryable(operation, error) or time.monotonic() >= deadline:
            raise RuntimeError(error)
        wait = delay + random.uniform(0, delay)
        print(
            f"{service} {' '.join(operation)}: Lex limit reached "
            f"({request.get('localeId', '')}); retrying in {wait:.0f}s",
            file=sys.stderr, flush=True,
        )
        time.sleep(wait)
        delay = min(delay * 2, MAX_DELAY_SECONDS)


def list_items(lex, operation, key, **request):
    while True:
        page = lex(operation, "--no-paginate", **request)
        yield from page[key]
        if not page.get("nextToken"):
            return
        request["nextToken"] = page["nextToken"]
