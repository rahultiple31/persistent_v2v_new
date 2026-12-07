#!/usr/bin/env bash
set -euo pipefail

backend_key="${TF_BACKEND_KEY}"
terraform_root="${TF_ROOT}"
bulk="${PROD_US_BULK:-false}"

skip_module() {
  printf '%s\n' "$1" > "$PLAN_ARTIFACT_DIR/skip-reason"
  rm -f -- "$PLAN_ARTIFACT_DIR/tfplan"
  exit 42
}

echo "Environment: $TARGET_ENVIRONMENT"
echo "Module: $TARGET_MODULE"
echo "AWS Region: ${AWS_REGION}"
echo "Terraform Root: $terraform_root"
echo "Backend Key: $backend_key"

if [[ "$TARGET_ENVIRONMENT" != prod-us &&
      "$TARGET_MODULE" != all &&
      "$TARGET_MODULE" != connect ]]; then

  echo "$TARGET_MODULE is a prod-us module choice." >&2
  exit 1
fi

# Validate existing environment root.
if [[ ! -d "$terraform_root" ]]; then
  echo "ERROR: Terraform root does not exist: $terraform_root" >&2
  exit 1
fi

if [[ ! -f "$terraform_root/backend.tf" ]]; then
  echo "ERROR: backend.tf is missing from $terraform_root" >&2

  echo "Available backend.tf files:"
  find environments -name backend.tf -type f

  exit 1
fi

cd "$terraform_root"

printf 'Terraform state: s3://%s/%s\n' \
  "${TF_BACKEND_BUCKET}" "$backend_key"

AWS_ROLE_ARN="${AWS_PROD_OIDC_ROLE_ARN:-}"

if [[ -z "$AWS_ROLE_ARN" ||
      "$AWS_ROLE_ARN" == \$\(* ]]; then

  echo "AWS OIDC role ARN is not configured for $TARGET_ENVIRONMENT." >&2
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

input_dir=""

cleanup() {
  if [[ -n "$input_dir" ]]; then
    rm -rf -- "$input_dir"
  fi

  rm -f -- "$AWS_WEB_IDENTITY_TOKEN_FILE"
}

trap cleanup EXIT

echo "Validating AWS authentication..."

caller_identity="$(aws sts get-caller-identity --output json)"
printf '%s\n' "$caller_identity"
if [[ -n "${EXPECTED_AWS_ACCOUNT_ID:-}" ]]; then
  account="$(python3 -c 'import json, sys; print(json.load(sys.stdin)["Account"])' <<< "$caller_identity")"
  if [[ "$account" != "$EXPECTED_AWS_ACCOUNT_ID" ]]; then
    echo "ERROR: Expected AWS account $EXPECTED_AWS_ACCOUNT_ID, received $account." >&2
    exit 1
  fi
fi

mkdir -p "$PLAN_ARTIFACT_DIR"

echo "Checking existing production state..."

if ! state_error=$(aws s3api head-object \
  --bucket "${TF_BACKEND_BUCKET}" \
  --key "$backend_key" \
  --region "${TF_BACKEND_REGION}" \
  2>&1 >/dev/null); then
  if [[ "$bulk" == true && "$state_error" == *'(404) when calling the HeadObject operation'* ]]; then
    skip_module "No existing Terraform state at $backend_key."
  fi
  printf '%s\n' "$state_error" >&2
  printf 'ERROR: Production state for %s is missing or inaccessible at s3://%s/%s\n' \
    "$TARGET_MODULE" "${TF_BACKEND_BUCKET}" "$backend_key" >&2
  echo "Verify IAM access or migrate the existing resources into the selected state key before rerunning." >&2
  exit 1
fi

input_args=()
target_args=()

if [[ "$TARGET_ENVIRONMENT" == prod-us ]]; then

  prod_us_input_prefix() {
    local uri="${1%/}"

    uri="${uri//<targetEnvironment>/$TARGET_ENVIRONMENT}"
    uri="${uri//<targetModule>/$TARGET_MODULE}"
    uri="${uri//<Target_environment>/$TARGET_ENVIRONMENT}"
    uri="${uri//<Terraform_module>/$TARGET_MODULE}"

    if [[ "$uri" == */terraform.tfstate ]]; then
      uri="${uri%/terraform.tfstate}"
    fi

    uri="${uri/\/terraform-state\/\/prod\//\/terraform-state\/prod\/}"

    if [[ ! "$uri" =~ ^s3://[^/[:space:]]+(/.*)?$ ]]; then
      echo "Invalid prod-us Terraform input S3 location." >&2
      return 1
    fi

    printf '%s/\n' "$uri"
  }

  primary_uri="${PROD_US_TF_INPUTS_S3_URI:-}"
  if [[ -z "$primary_uri" || "$primary_uri" == \$\(* ]]; then
    primary_uri="${DEFAULT_PROD_US_TF_INPUTS_S3_URI:-}"
  fi

  inputs_root="s3://${TF_BACKEND_BUCKET}/terraform-state/prod"
  # Keep the configured locations and existing shared bundle ahead of the additional defaults.
  input_candidates=(
    "$primary_uri"
    "${PROD_US_TF_INPUTS_FALLBACK_S3_URI:-}"
    "$inputs_root/$TARGET_ENVIRONMENT/all/"
    "${DEFAULT_PROD_US_TF_INPUTS_S3_URI:-}"
    "$inputs_root/$TARGET_ENVIRONMENT/$TARGET_MODULE/"
    "$inputs_root/${AWS_REGION}/all/"
    "${DEFAULT_PROD_US_TF_INPUTS_FALLBACK_S3_URI:-}"
  )

  input_dir="$(mktemp -d)"
  selected_uri=""
  checked_uris=()
  declare -A checked_prefixes=()
  for candidate in "${input_candidates[@]}"; do
    if [[ -z "$candidate" || "$candidate" == \$\(* ]]; then
      continue
    fi
    candidate_uri="$(prod_us_input_prefix "$candidate")"
    if [[ -n "${checked_prefixes[$candidate_uri]:-}" ]]; then
      continue
    fi
    checked_prefixes["$candidate_uri"]=1
    checked_uris+=("${candidate_uri}prod-us.tfvars.json")

    bundle_dir="$(mktemp -d "$input_dir/bundle.XXXXXX")"
    printf 'Checking Terraform inputs at %sprod-us.tfvars.json\n' "$candidate_uri"
    aws s3 sync "$candidate_uri" "$bundle_dir" \
      --only-show-errors \
      --exclude 'terraform.tfstate' \
      --exclude 'terraform.tfstate.tflock' \
      --exclude '*/terraform.tfstate' \
      --exclude '*/terraform.tfstate.tflock'

    if [[ -s "$bundle_dir/prod-us.tfvars.json" ]]; then
      selected_uri="$candidate_uri"
      break
    fi
  done

  if [[ -z "$selected_uri" ]]; then
    if [[ "$bulk" == true ]]; then
      skip_module 'The approved prod-us.tfvars.json input bundle is missing or empty.'
    fi
    echo "ERROR: prod-us.tfvars.json is missing or empty." >&2
    echo "Checked S3 object locations:" >&2
    printf '  %s\n' "${checked_uris[@]}" >&2
    echo "Upload the approved bundle or set PROD_US_TF_INPUTS_S3_URI to its S3 folder." >&2
    exit 1
  fi

  if [[ -e .prod-inputs ]]; then
    echo "ERROR: .prod-inputs already exists." >&2
    exit 1
  fi

  mv -T -- "$bundle_dir" .prod-inputs

  printf '%s\n' "$selected_uri" \
    > "$PLAN_ARTIFACT_DIR/prod-us-input-uri"

  terraform_input_file="$input_dir/prod-us.normalized.tfvars.json"

  # Normalize legacy Terraform variable names.

  python3 - .prod-inputs/prod-us.tfvars.json "$terraform_input_file" <<'PY'
import json
import sys
from pathlib import Path


def rename_key(values, old_name, new_name):
    if old_name in values:
        old_value = values.pop(old_name)

        if new_name in values and values[new_name] != old_value:
            raise SystemExit(
                f"Conflicting Terraform input keys: "
                f"{old_name} and {new_name}"
            )

        values[new_name] = old_value


source, destination = map(Path, sys.argv[1:])

inputs = json.loads(source.read_text(encoding="utf-8"))

if not isinstance(inputs, dict) or not inputs:
    raise SystemExit(
        "prod-us.tfvars.json must contain a non-empty JSON object."
    )

rename_key(inputs, "prod_us_v2v", "prod_us_prod")

rename_key(
    inputs,
    "prod_us_v2v_network",
    "prod_us_prod_network"
)

rename_key(
    inputs,
    "v2v_runtime_settings",
    "prod_runtime_settings"
)

runtime_settings = inputs.get("prod_runtime_settings")

if isinstance(runtime_settings, dict):
    rename_key(
        runtime_settings,
        "v2v_dist_path",
        "prod_dist_path"
    )

destination.write_text(
    json.dumps(inputs),
    encoding="utf-8"
)
PY

  input_args+=("-var-file=$terraform_input_file")

  (
    cd .prod-inputs

    find . -type f -print0 |
      sort -z |
      xargs -0 -r sha256sum
  ) > "$PLAN_ARTIFACT_DIR/prod-us-inputs.sha256"

fi

echo "Running Terraform Init..."

terraform init \
  -reconfigure \
  -input=false \
  -backend-config="bucket=${TF_BACKEND_BUCKET}" \
  -backend-config="key=$backend_key" \
  -backend-config="region=${TF_BACKEND_REGION}" \
  -backend-config="encrypt=true" \
  -backend-config="use_lockfile=true"

echo "Running Terraform formatting checks..."

terraform fmt -check -recursive . || {
  echo "WARNING: Terraform formatting changes are required."
}

terraform fmt -check -recursive \
  "${BUILD_SOURCESDIRECTORY}/${TF_MODULE_DIRECTORY}" || {
    echo "WARNING: Module formatting changes are required."
  }

echo "Running Terraform Validate..."

terraform validate

echo "Installing Checkov..."

python3 -m venv "${AGENT_TEMPDIRECTORY}/checkov-venv"

"${AGENT_TEMPDIRECTORY}/checkov-venv/bin/pip" \
  install --upgrade pip

"${AGENT_TEMPDIRECTORY}/checkov-venv/bin/pip" \
  install checkov

"${AGENT_TEMPDIRECTORY}/checkov-venv/bin/checkov" \
  -d . \
  --framework terraform \
  --soft-fail

"${AGENT_TEMPDIRECTORY}/checkov-venv/bin/checkov" \
  -d "${BUILD_SOURCESDIRECTORY}/${TF_MODULE_DIRECTORY}" \
  --framework terraform \
  --soft-fail

if [[ -n "${TERRAFORM_RESOURCE_TARGET:-}" ]]; then

  echo "Selected Terraform resource: $TERRAFORM_RESOURCE_TARGET"
  target_args+=("-target=$TERRAFORM_RESOURCE_TARGET")

elif [[ "$TARGET_MODULE" != all ]]; then

  echo "Selected Terraform module: $TARGET_MODULE"

  # Validate the selected root module name.

  python3 - "$TARGET_MODULE" <<'PY'
import json
import sys
from pathlib import Path

target = sys.argv[1]

manifest = Path(".terraform/modules/modules.json")

if not manifest.is_file():
    raise SystemExit(
        "Terraform module manifest was not found."
    )

modules = json.loads(
    manifest.read_text(encoding="utf-8")
).get("Modules", [])

available = sorted(
    module["Key"]
    for module in modules
    if module.get("Key")
    and "." not in module["Key"]
)

if target not in available:
    raise SystemExit(
        f"Terraform module '{target}' was not found.\n"
        f"Available root modules: {', '.join(available)}"
    )

print(f"Validated Terraform module: {target}")
PY

  target_args+=("-target=module.${TARGET_MODULE}")

  if [[ "$bulk" == true ]]; then
    case "$TARGET_MODULE" in
      prod_lambda_core_security_group) target_args+=('-target=aws_security_group.lambda_core[0]') ;;
      prod_connect_data_tables) target_args+=('-target=module.v2v_connect_data_tables') ;;
      prod_foundation) target_args+=('-target=module.v2v_foundation') ;;
      s3_prod) target_args+=('-target=module.s3_v2v') ;;
      ssm_prod) target_args+=('-target=module.ssm_v2v') ;;
    esac
  fi

else

  echo "Full environment deployment selected."

fi

echo "Running Terraform Plan..."

plan_args=(
  -input=false
  -lock-timeout=5m
  "${input_args[@]}"
  "${target_args[@]}"
  -out="$PLAN_ARTIFACT_DIR/tfplan"
)
if [[ "$bulk" == true ]]; then
  events="$input_dir/terraform-plan.jsonl"
  if terraform plan -json "${plan_args[@]}" > "$events"; then
    terraform show -no-color "$PLAN_ARTIFACT_DIR/tfplan"
  else
    status=0
    python3 - "$events" <<'PY' || status=$?
import json
from pathlib import Path
import re
import sys

def missing_prerequisite(diagnostic):
    summary = diagnostic["summary"]
    detail = diagnostic.get("detail") or ""
    if summary == "No value for required variable":
        return True
    if summary == "Invalid function argument" and "no file exists at" in detail.lower():
        return True
    address = diagnostic.get("address") or ""
    return bool(
        re.search(r"(^|\.)data\.", address)
        and re.search(r"no matching|couldn.t find resource|not found|does not exist",
                      f"{summary} {detail}", re.IGNORECASE)
    )

diagnostics = []
for line in Path(sys.argv[1]).read_text(encoding="utf-8").splitlines():
    event = json.loads(line)
    if event.get("type") == "diagnostic" and event["diagnostic"]["severity"] == "error":
        diagnostics.append(event["diagnostic"])

for diagnostic in diagnostics:
    print(diagnostic["summary"], diagnostic.get("detail") or "", sep="\n", file=sys.stderr)
if diagnostics and all(map(missing_prerequisite, diagnostics)):
    raise SystemExit(42)
if diagnostics and all(
    item.get("summary") == "Moved resource instances excluded by targeting"
    for item in diagnostics
):
    raise SystemExit(43)
PY
    if (( status == 42 )); then
      skip_module 'Terraform reported a missing required input, file, or AWS data source.'
    elif (( status == 43 )); then
      skip_module 'A required state move falls outside this module target.'
    fi
    echo "Terraform plan failed for $TARGET_MODULE." >&2
    exit 1
  fi
else
  terraform plan "${plan_args[@]}"
fi

if [[ -n "${TERRAFORM_RESOURCE_TARGET:-}" ]]; then
  terraform show -json "$PLAN_ARTIFACT_DIR/tfplan" | python3 -c '
import json
import sys

target = sys.argv[1]
unexpected = [
    resource["address"]
    for resource in json.load(sys.stdin).get("resource_changes", [])
    if resource["mode"] == "managed"
    and resource["change"]["actions"] != ["no-op"]
    and resource["address"] != target
]

if unexpected:
    raise SystemExit("Unexpected managed resource changes: " + ", ".join(unexpected))
' "$TERRAFORM_RESOURCE_TARGET"
fi

printf '%s\n' "$backend_key" \
  > "$PLAN_ARTIFACT_DIR/backend-key"

printf '%s\n' "$terraform_root" \
  > "$PLAN_ARTIFACT_DIR/terraform-root"

printf '%s\n' "$TARGET_MODULE" \
  > "$PLAN_ARTIFACT_DIR/target-module"

printf '%s\n' "${BUILD_SOURCEVERSION}" \
  > "$PLAN_ARTIFACT_DIR/source-version"

if [[ "$TARGET_ENVIRONMENT" == prod-us ]]; then

  (
    cd "$BUILD_SOURCESDIRECTORY"

    package_directories=()

    if [[ -d modules-prod/lambda-connect-daily-ctr-consolidation ]]; then

      package_directories+=(
        modules-prod/lambda-connect-daily-ctr-consolidation
      )

    fi

    if [[ -d "$terraform_root/metadata" ]]; then

      package_directories+=(
        "$terraform_root/metadata"
      )

    fi

    if [[ "${#package_directories[@]}" -gt 0 ]]; then

      find "${package_directories[@]}" \
        -type f \
        -name '*.zip' \
        -print0 |
        tar --null \
          -czf "$PLAN_ARTIFACT_DIR/lambda-packages.tar.gz" \
          -T -

    else

      tar -czf "$PLAN_ARTIFACT_DIR/lambda-packages.tar.gz" \
        --files-from /dev/null

    fi
  )

fi

# Preserve Terraform provider versions.

if [[ ! -f .terraform.lock.hcl ]]; then
  echo "ERROR: Terraform dependency lock file is missing." >&2
  exit 1
fi

cp .terraform.lock.hcl "$PLAN_ARTIFACT_DIR/"

echo "Terraform Plan completed successfully."
echo "Environment: $TARGET_ENVIRONMENT"
echo "Module: $TARGET_MODULE"
echo "State: $backend_key"
