#!/usr/bin/env bash
set -euo pipefail

backend_key="${TF_BACKEND_KEY}"
terraform_root="${TF_ROOT}"

echo "Environment: $TARGET_ENVIRONMENT"
echo "Module: $TARGET_MODULE"
echo "Terraform Root: $terraform_root"
echo "Backend Key: $backend_key"

if [[ ! -f "$terraform_root/backend.tf" ]]; then

  echo "ERROR: backend.tf is missing from $terraform_root" >&2

  exit 1
fi

cd "$terraform_root"

AWS_ROLE_ARN="${AWS_PROD_OIDC_ROLE_ARN:-}"

if [[ -z "$AWS_ROLE_ARN" ||
      "$AWS_ROLE_ARN" == \$\(* ]]; then

  echo "AWS OIDC role ARN is not configured." >&2

  exit 1
fi

OIDC_RESPONSE="$(curl --fail-with-body -sS \
  -X POST \
  -H "Authorization: Bearer ${SYSTEM_ACCESSTOKEN}" \
  -H "Content-Length: 0" \
  "${SYSTEM_OIDCREQUESTURI}?api-version=7.1-preview.1")"

OIDC_TOKEN="$(printf '%s' "$OIDC_RESPONSE" |
  python3 -c 'import json, sys; print(json.load(sys.stdin).get("oidcToken", ""))')"

if [[ -z "$OIDC_TOKEN" ]]; then

  echo "Azure DevOps did not return an OIDC token." >&2

  exit 1
fi

umask 077

AWS_WEB_IDENTITY_TOKEN_FILE="${AGENT_TEMPDIRECTORY}/aws-oidc-token"

printf '%s' "$OIDC_TOKEN" > "$AWS_WEB_IDENTITY_TOKEN_FILE"

export AWS_ROLE_ARN
export AWS_WEB_IDENTITY_TOKEN_FILE

export AWS_ROLE_SESSION_NAME="azure-pipelines-${TARGET_ENVIRONMENT}-${BUILD_BUILDID}"

trap 'rm -f -- "$AWS_WEB_IDENTITY_TOKEN_FILE"' EXIT

caller_identity="$(aws sts get-caller-identity --output json)"
printf '%s\n' "$caller_identity"
if [[ -n "${EXPECTED_AWS_ACCOUNT_ID:-}" ]]; then
  account="$(python3 -c 'import json, sys; print(json.load(sys.stdin)["Account"])' <<< "$caller_identity")"
  if [[ "$account" != "$EXPECTED_AWS_ACCOUNT_ID" ]]; then
    echo "ERROR: Expected AWS account $EXPECTED_AWS_ACCOUNT_ID, received $account." >&2
    exit 1
  fi
fi

if [[ ! -s "$PLAN_ARTIFACT_DIR/tfplan" ]]; then

  echo "ERROR: Terraform plan artifact is missing or empty." >&2

  exit 1
fi

# Validate backend key.

if ! cmp -s "$PLAN_ARTIFACT_DIR/backend-key" \
  <(printf '%s\n' "$backend_key"); then

  echo "ERROR: Terraform backend key differs from the plan." >&2

  exit 1
fi

# Validate Terraform root.

if ! cmp -s "$PLAN_ARTIFACT_DIR/terraform-root" \
  <(printf '%s\n' "$terraform_root"); then

  echo "ERROR: Terraform root differs from the plan." >&2

  exit 1
fi

# Validate selected module.

if ! cmp -s "$PLAN_ARTIFACT_DIR/target-module" \
  <(printf '%s\n' "$TARGET_MODULE"); then

  echo "ERROR: Selected module differs from the plan." >&2

  exit 1
fi

# Validate Git commit.

if ! cmp -s "$PLAN_ARTIFACT_DIR/source-version" \
  <(git rev-parse HEAD); then

  echo "ERROR: Git source version differs from the plan." >&2

  exit 1
fi

# Restore Terraform provider lock file.

cp "$PLAN_ARTIFACT_DIR/.terraform.lock.hcl" .

if [[ "$TARGET_ENVIRONMENT" == prod-us ]]; then

  selected_uri="$(cat "$PLAN_ARTIFACT_DIR/prod-us-input-uri")"

  mkdir -p .prod-inputs

  aws s3 sync "$selected_uri" .prod-inputs/ \
    --only-show-errors \
    --exclude 'terraform.tfstate' \
    --exclude 'terraform.tfstate.tflock' \
    --exclude '*/terraform.tfstate' \
    --exclude '*/terraform.tfstate.tflock'

  if [[ ! -s .prod-inputs/prod-us.tfvars.json ]]; then

    echo "ERROR: prod-us.tfvars.json is missing or empty." >&2

    exit 1
  fi

  # Verify input files have not changed.

  if ! (
    cd .prod-inputs

    find . -type f -print0 |
      sort -z |
      xargs -0 -r sha256sum

  ) | cmp -s - "$PLAN_ARTIFACT_DIR/prod-us-inputs.sha256"; then

    echo "ERROR: Terraform input files differ from the files used during Plan." >&2

    exit 1
  fi

  # Restore Lambda deployment packages.

  if [[ -f "$PLAN_ARTIFACT_DIR/lambda-packages.tar.gz" ]]; then

    tar -xzf "$PLAN_ARTIFACT_DIR/lambda-packages.tar.gz" \
      -C "$BUILD_SOURCESDIRECTORY"

  fi

fi

aws s3api head-object \
  --bucket "${TF_BACKEND_BUCKET}" \
  --key "$backend_key" \
  --region "${TF_BACKEND_REGION}" \
  > /dev/null || {

    printf 'ERROR: Production state for %s is missing or inaccessible at s3://%s/%s\n' \
      "$TARGET_MODULE" "${TF_BACKEND_BUCKET}" "$backend_key" >&2

    exit 1
  }

echo "Running Terraform Init..."

terraform init \
  -reconfigure \
  -input=false \
  -lockfile=readonly \
  -backend-config="bucket=${TF_BACKEND_BUCKET}" \
  -backend-config="key=$backend_key" \
  -backend-config="region=${TF_BACKEND_REGION}" \
  -backend-config="encrypt=true" \
  -backend-config="use_lockfile=true"

echo "Applying the saved Terraform plan..."

# Apply uses the targeting recorded in the saved plan.

terraform apply \
  -input=false \
  -lock-timeout=5m \
  "$PLAN_ARTIFACT_DIR/tfplan"

echo "Terraform Apply completed successfully."
echo "Environment: $TARGET_ENVIRONMENT"
echo "Module: $TARGET_MODULE"
echo "State: $backend_key"
