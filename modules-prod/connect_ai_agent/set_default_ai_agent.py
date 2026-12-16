"""Set the assistant's default AI agent for one orchestrator use case.

The console's "Default AI Agent Configurations" table (for example the
"Self Service" row) is stored on the assistant as orchestratorConfigurationList
entries, set with UpdateAssistantAIAgent. Neither the aws nor the awscc
provider has a resource for it, so terraform_data runs this script.

Input (environment variable DEFAULT_AI_AGENT, JSON):
  assistant_id, region, account_id, aws_profile,
  ai_agent_id (UUID), qualifier ("$LATEST" or a version number),
  use_case (for example "Connect.SelfService").

It reads the assistant first and changes nothing if the use case already
points at the agent, then checks the result after an update.
"""

import json
import os
import subprocess
import sys


def aws(config, service, operation, *args):
    command = [
        "aws", service, operation, *args,
        "--region", config["region"],
        "--output", "json", "--no-cli-pager", "--no-cli-auto-prompt",
    ]
    if config.get("aws_profile"):
        command.extend(["--profile", config["aws_profile"]])
    result = subprocess.run(command, capture_output=True, text=True, timeout=60, check=False)
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or f"{operation} failed.")
    return json.loads(result.stdout) if result.stdout.strip() else {}


def agent_key(value):
    """Return (agent UUID, qualifier) from an ID, ID:qualifier or ARN."""
    resource = value.rsplit("/", 1)[-1]
    agent_id, _, qualifier = resource.partition(":")
    return agent_id, qualifier or "$LATEST"


def current_entry(config):
    assistant = aws(config, "qconnect", "get-assistant", "--assistant-id", config["assistant_id"])["assistant"]
    for entry in assistant.get("orchestratorConfigurationList") or []:
        if entry.get("orchestratorUseCase") == config["use_case"]:
            return entry
    return None


def main():
    config = json.loads(os.environ["DEFAULT_AI_AGENT"])
    for key in ("assistant_id", "region", "account_id", "ai_agent_id", "qualifier", "use_case"):
        if not config.get(key):
            raise ValueError(f"{key} is required.")
    if aws(config, "sts", "get-caller-identity")["Account"] != config["account_id"]:
        raise RuntimeError("AWS credentials do not match the assistant's account.")

    wanted = (config["ai_agent_id"], config["qualifier"])
    entry = current_entry(config)
    if entry and agent_key(entry.get("aiAgentId", "")) == wanted:
        print(f"{config['use_case']} already uses {wanted[0]}:{wanted[1]}; nothing to change.")
        return

    print(f"{config['use_case']} was {entry.get('aiAgentId') if entry else 'not set'}; setting {wanted[0]}:{wanted[1]}.")
    aws(
        config, "qconnect", "update-assistant-ai-agent",
        "--assistant-id", config["assistant_id"],
        "--ai-agent-type", "ORCHESTRATION",
        "--orchestrator-use-case", config["use_case"],
        "--configuration", json.dumps({"aiAgentId": f"{wanted[0]}:{wanted[1]}"}),
    )

    entry = current_entry(config)
    if not entry or agent_key(entry.get("aiAgentId", "")) != wanted:
        raise RuntimeError(
            f"After the update, {config['use_case']} is {entry.get('aiAgentId') if entry else 'not set'}, "
            f"not {wanted[0]}:{wanted[1]}."
        )
    print(f"{config['use_case']} now uses {wanted[0]}:{wanted[1]}.")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:  # report the reason, fail the apply
        print(f"set_default_ai_agent: {error}", file=sys.stderr)
        sys.exit(1)
