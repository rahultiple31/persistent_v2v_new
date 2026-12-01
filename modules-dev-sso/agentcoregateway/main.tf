##################################################
# Update Existing Target
##################################################

resource "terraform_data" "update_existing_target" {
  triggers_replace = [
    var.gateway_id,
    var.existing_target_id,
    jsonencode(local.existing_target_schema)
  ]

  provisioner "local-exec" {
    interpreter = ["/bin/bash", "-c"]

    command = <<-EOT
set -euo pipefail

REGION="${local.aws_region}"
GATEWAY_ID="${var.gateway_id}"
TARGET_ID="${var.existing_target_id}"

# Write schema safely without shell-escaping issues
cat << 'EOF' > /tmp/existing_schema.json
${jsonencode(local.existing_target_schema)}
EOF

# 1. Fetch existing target metadata (name, lambdaArn, credentialProviderConfigurations)
aws bedrock-agentcore-control get-gateway-target \
  --region "$REGION" \
  --gateway-identifier "$GATEWAY_ID" \
  --target-id "$TARGET_ID" > /tmp/existing_target.json

# 2. Build updated targetConfiguration JSON
python3 - << 'PY'
import json

with open("/tmp/existing_target.json") as f:
    existing = json.load(f)

with open("/tmp/existing_schema.json") as f:
    new_schema = json.load(f)

lambda_arn = existing["targetConfiguration"]["mcp"]["lambda"]["lambdaArn"]

payload = {
    "mcp": {
        "lambda": {
            "lambdaArn": lambda_arn,
            "toolSchema": {
                "inlinePayload": new_schema
            }
        }
    }
}

with open("/tmp/update_target.json", "w") as f:
    json.dump(payload, f, indent=2)

with open("/tmp/existing_name.txt", "w") as f:
    f.write(existing["name"])

creds = existing.get(
    "credentialProviderConfigurations",
    [{"credentialProviderType": "GATEWAY_IAM_ROLE"}]
)
with open("/tmp/existing_creds.json", "w") as f:
    json.dump(creds, f)
PY

EXISTING_NAME=$(cat /tmp/existing_name.txt)

echo "===== UPDATE TARGET PAYLOAD ====="
cat /tmp/update_target.json

# 3. Update existing gateway target
aws bedrock-agentcore-control update-gateway-target \
  --region "$REGION" \
  --gateway-identifier "$GATEWAY_ID" \
  --target-id "$TARGET_ID" \
  --name "$EXISTING_NAME" \
  --target-configuration file:///tmp/update_target.json \
  --credential-provider-configurations file:///tmp/existing_creds.json
EOT
  }
}

##################################################
# Create (or Update) Interaction Target
##################################################

resource "terraform_data" "create_interaction_target" {
  triggers_replace = [
    var.gateway_id,
    var.interaction_lambda_arn,
    jsonencode(local.interaction_schema)
  ]

  provisioner "local-exec" {
    interpreter = ["/bin/bash", "-c"]

    command = <<-EOT
set -euo pipefail

REGION="${local.aws_region}"
GATEWAY_ID="${var.gateway_id}"
TARGET_NAME="Interaction-Target"

cat << 'EOF' > /tmp/interaction_target.json
{
  "mcp": {
    "lambda": {
      "lambdaArn": "${var.interaction_lambda_arn}",
      "toolSchema": {
        "inlinePayload": ${jsonencode(local.interaction_schema)}
      }
    }
  }
}
EOF

echo "===== INTERACTION TARGET PAYLOAD ====="
cat /tmp/interaction_target.json

# Check if target already exists so re-runs update instead of failing
aws bedrock-agentcore-control list-gateway-targets \
  --region "$REGION" \
  --gateway-identifier "$GATEWAY_ID" > /tmp/all_targets.json

EXISTING_INTERACTION_ID=$(python3 - << 'PY'
import json
with open("/tmp/all_targets.json") as f:
    data = json.load(f)
matches = [t["targetId"] for t in data.get("items", []) if t.get("name") == "Interaction-Target"]
print(matches[0] if matches else "")
PY
)

if [ -n "$EXISTING_INTERACTION_ID" ]; then
  echo "Target '$TARGET_NAME' already exists ($EXISTING_INTERACTION_ID). Updating..."
  aws bedrock-agentcore-control update-gateway-target \
    --region "$REGION" \
    --gateway-identifier "$GATEWAY_ID" \
    --target-id "$EXISTING_INTERACTION_ID" \
    --name "$TARGET_NAME" \
    --target-configuration file:///tmp/interaction_target.json \
    --credential-provider-configurations '[{"credentialProviderType": "GATEWAY_IAM_ROLE"}]'
else
  echo "Creating new target '$TARGET_NAME'..."
  aws bedrock-agentcore-control create-gateway-target \
    --region "$REGION" \
    --gateway-identifier "$GATEWAY_ID" \
    --name "$TARGET_NAME" \
    --target-configuration file:///tmp/interaction_target.json \
    --credential-provider-configurations '[{"credentialProviderType": "GATEWAY_IAM_ROLE"}]'
fi
EOT
  }

  depends_on = [
    terraform_data.update_existing_target
  ]
}
