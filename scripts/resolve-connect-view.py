"""Resolve a customer-managed Amazon Connect view ARN by name, for a Terraform
external data source. Read-only.

The AWS and awscc providers have no data source that finds a view by name, so
prod-us uses this to link the Views flow (layer 12) to the views created in
layer 11 without referencing that layer's state.

Query (JSON on stdin): instance_arn, view_name, region.
Result: view_arn (unqualified), view_id.
"""

import json
import re
import subprocess
import sys


def list_views(instance_id, region):
    request = {"InstanceId": instance_id, "Type": "CUSTOMER_MANAGED"}
    while True:
        result = subprocess.run([
            "aws", "connect", "list-views",
            "--region", region,
            "--cli-input-json", json.dumps(request),
            "--output", "json",
            "--no-cli-pager",
        ], text=True, capture_output=True)
        if result.returncode:
            raise RuntimeError("connect list-views failed: " + result.stderr.strip())
        response = json.loads(result.stdout or "{}")
        yield from response.get("ViewsSummaryList", [])
        if not response.get("NextToken"):
            return
        request["NextToken"] = response["NextToken"]


def resolve(query):
    instance_arn = query["instance_arn"]
    if not re.fullmatch(r"arn:aws:connect:[a-z0-9-]+:[0-9]{12}:instance/[0-9a-f-]{36}", instance_arn):
        raise ValueError("instance_arn must be a Connect instance ARN")
    matches = [
        view for view in list_views(instance_arn.rsplit("/", 1)[1], query["region"])
        if view.get("Name") == query["view_name"]
    ]
    if len(matches) != 1:
        raise ValueError(
            f"Expected one view named {query['view_name']!r}; found {len(matches)}. "
            "Deploy the views layer first."
        )
    arn = matches[0]["Arn"].split(":$")[0]
    return {"view_arn": arn, "view_id": matches[0]["Id"]}


def main():
    try:
        print(json.dumps(resolve(json.load(sys.stdin))))
    except Exception as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
