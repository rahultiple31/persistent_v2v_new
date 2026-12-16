"""Resolve the Q in Connect assistant (and optionally an AI agent version) for a
Connect instance, for a Terraform external data source. Read-only.

The assistant is either pre-existing or created by stage L04a (D11,
modules-prod/ai_domain); either way it is found through the instance's
WISDOM_ASSISTANT integration association. When agent_name is given, the
newest published version of that AI agent is returned as well, so later
layers (Main-IB-Flow) can use it without referencing the AI agent's state.

Query (JSON on stdin): instance_arn, agent_name (may be ""), region.
Result: assistant_arn, assistant_id, agent_arn, agent_version_arn ("" when
agent_name is empty).
"""

import json
import re
import subprocess
import sys


def aws(service, operation, payload, region):
    result = subprocess.run([
        "aws", service, operation,
        "--region", region,
        "--cli-input-json", json.dumps(payload),
        "--output", "json",
        "--no-cli-pager",
    ], text=True, capture_output=True)
    if result.returncode:
        raise RuntimeError(f"{service} {operation} failed: " + result.stderr.strip())
    return json.loads(result.stdout or "{}")


def paged(service, operation, payload, key, region):
    request = dict(payload)
    token_name = "NextToken" if service == "connect" else "nextToken"
    while True:
        response = aws(service, operation, request, region)
        yield from response.get(key, [])
        if not response.get(token_name):
            return
        request[token_name] = response[token_name]


def resolve(query):
    instance_arn = query["instance_arn"]
    region = query["region"]
    agent_name = query.get("agent_name", "")

    if not re.fullmatch(r"arn:aws:connect:[a-z0-9-]+:[0-9]{12}:instance/[0-9a-f-]{36}", instance_arn):
        raise ValueError("instance_arn must be a Connect instance ARN")
    instance_id = instance_arn.rsplit("/", 1)[1]

    assistants = [
        item["IntegrationArn"]
        for item in paged("connect", "list-integration-associations", {
            "InstanceId": instance_id,
            "IntegrationType": "WISDOM_ASSISTANT",
        }, "IntegrationAssociationSummaryList", region)
        if ":assistant/" in item.get("IntegrationArn", "")
    ]
    if len(assistants) != 1:
        raise ValueError(
            f"Expected one Q in Connect assistant associated with {instance_id}; "
            f"found {len(assistants)}. Create or associate the assistant first (TODO in PHASE2_CHANGES.md)."
        )
    assistant_arn = assistants[0]
    assistant_id = assistant_arn.rsplit("/", 1)[1]

    result = {
        "assistant_arn": assistant_arn,
        "assistant_id": assistant_id,
        "agent_arn": "",
        "agent_version_arn": "",
    }
    if not agent_name:
        return result

    agents = [
        item for item in paged("qconnect", "list-ai-agents", {
            "assistantId": assistant_id,
            "origin": "CUSTOMER",
        }, "aiAgentSummaries", region)
        if item.get("name") == agent_name
    ]
    if len(agents) != 1:
        raise ValueError(f"Expected one AI agent named {agent_name}; found {len(agents)}. Deploy btsgsd_support_agent first.")
    agent_arn = agents[0]["aiAgentArn"].removesuffix(":$LATEST")

    versions = [
        int(item["versionNumber"])
        for item in paged("qconnect", "list-ai-agent-versions", {
            "assistantId": assistant_id,
            "aiAgentId": agents[0]["aiAgentId"],
        }, "aiAgentVersionSummaries", region)
        if item.get("versionNumber") is not None
    ]
    if not versions:
        raise ValueError(f"AI agent {agent_name} has no published version.")

    result["agent_arn"] = agent_arn
    result["agent_version_arn"] = f"{agent_arn}:{max(versions)}"
    return result


def main():
    try:
        print(json.dumps(resolve(json.load(sys.stdin))))
    except Exception as error:  # Terraform shows stderr when the program fails.
        print(str(error), file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
