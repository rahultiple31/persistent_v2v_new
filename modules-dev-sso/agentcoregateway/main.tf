##################################################
# 1) Update Existing Target (target-quick-start-fbs3nm)
##################################################

resource "terraform_data" "update_existing_target" {
  triggers_replace = [
    var.gateway_id,
    var.existing_target_id,
    var.existing_target_name,
    var.existing_lambda_arn,
    jsonencode(local.existing_target_schema)
  ]

  provisioner "local-exec" {
    interpreter = ["/bin/bash", "-c"]

    command = <<-EOT
set -euo pipefail

cat << 'EOF' > /tmp/update_target.json
{
  "mcp": {
    "lambda": {
      "lambdaArn": "${var.existing_lambda_arn}",
      "toolSchema": {
        "inlinePayload": ${jsonencode(local.existing_target_schema)}
      }
    }
  }
}
EOF

aws bedrock-agentcore-control update-gateway-target \
  --region "${local.aws_region}" \
  --gateway-identifier "${var.gateway_id}" \
  --target-id "${var.existing_target_id}" \
  --name "${var.existing_target_name}" \
  --target-configuration file:///tmp/update_target.json \
  --credential-provider-configurations '[{"credentialProviderType": "GATEWAY_IAM_ROLE"}]'
EOT
  }
}

##################################################
# Gateway role: permission to invoke the Interaction Lambda
# (AgentCore refuses to create the target without it)
##################################################

resource "aws_iam_role_policy" "invoke_interaction_lambda" {
  name = "InvokeServiceNowInteraction"
  role = var.gateway_role_name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = "lambda:InvokeFunction"
        Resource = var.interaction_lambda_arn
      }
    ]
  })
}

##################################################
# 2) Create New Target (Target-2)
##################################################

resource "terraform_data" "create_interaction_target" {
  triggers_replace = [
    var.gateway_id,
    var.interaction_target_name,
    var.interaction_lambda_arn,
    jsonencode(local.interaction_schema)
  ]

  provisioner "local-exec" {
    interpreter = ["/bin/bash", "-c"]

    command = <<-EOT
set -euo pipefail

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

# A new IAM policy can take a few seconds to reach AgentCore, so retry while
# it still reports the missing invoke permission.
for attempt in 1 2 3 4 5 6; do
  if output=$(aws bedrock-agentcore-control create-gateway-target \
    --region "${local.aws_region}" \
    --gateway-identifier "${var.gateway_id}" \
    --name "${var.interaction_target_name}" \
    --target-configuration file:///tmp/interaction_target.json \
    --credential-provider-configurations '[{"credentialProviderType": "GATEWAY_IAM_ROLE"}]' 2>&1); then
    echo "$output"
    exit 0
  fi
  echo "$output" >&2
  case "$output" in
    *"lacks"*"permission"*)
      echo "Waiting for the gateway role permission (attempt $attempt of 6)" >&2
      sleep 10
      ;;
    *) exit 1 ;;
  esac
done
exit 1
EOT
  }

  depends_on = [
    terraform_data.update_existing_target,
    aws_iam_role_policy.invoke_interaction_lambda
  ]
}
