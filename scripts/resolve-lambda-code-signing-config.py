"""Resolve the Lambda code-signing config that trusts an AWS Signer profile,
for a Terraform external data source. Read-only.

Terraform can read a code-signing config only by its ARN, so prod-us uses this
to link the Lambdas (stages L02c and L08v) to the config created in stage L02a
(modules-prod/lambda_code_signing) without referencing that module's state.
The config is the one whose allowed publishers include the current version of
the named signing profile.

Query (JSON on stdin): profile_name, region.
Result: code_signing_config_arn, signing_profile_version_arn.
"""

import json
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


def list_configs(region):
    request = {}
    while True:
        response = aws("lambda", "list-code-signing-configs", request, region)
        yield from response.get("CodeSigningConfigs", [])
        if not response.get("NextMarker"):
            return
        request["Marker"] = response["NextMarker"]


def resolve(query):
    region = query["region"]
    profile = aws("signer", "get-signing-profile", {"profileName": query["profile_name"]}, region)
    version_arn = profile.get("profileVersionArn", "")
    if profile.get("status") != "Active" or not version_arn:
        raise ValueError(
            f"Signing profile {query['profile_name']!r} is not active. Deploy stage L02a "
            "(lambda_code_signing) first."
        )
    matches = [
        config["CodeSigningConfigArn"]
        for config in list_configs(region)
        if version_arn in config.get("AllowedPublishers", {}).get("SigningProfileVersionArns", [])
    ]
    if len(matches) != 1:
        raise ValueError(
            f"Expected one code-signing config for {query['profile_name']!r}; found "
            f"{len(matches)}. Deploy stage L02a (lambda_code_signing) first."
        )
    return {"code_signing_config_arn": matches[0], "signing_profile_version_arn": version_arn}


def main():
    try:
        print(json.dumps(resolve(json.load(sys.stdin))))
    except Exception as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
