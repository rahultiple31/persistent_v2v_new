#!/usr/bin/env bash
set -euo pipefail
umask 077

action=$1
environment=$2
repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
tf_root="$repo_root/environments/$environment"
plan_file="$PLAN_DIR/tfplan"

export TF_IN_AUTOMATION=1 TF_INPUT=0 AWS_PAGER=''

if [[ -z "${PROD_TF_BACKEND_KEY:-}" || "$PROD_TF_BACKEND_KEY" == '$('* ]]; then
  echo "Set PROD_TF_BACKEND_KEY to the existing state key for $environment." >&2
  exit 1
fi

plan_context=$(printf '%s\n' "$tf_root" "$BACKEND_BUCKET" "$PROD_TF_BACKEND_KEY" "$BACKEND_REGION")
if [[ "$action" == apply ]]; then
  test -s "$plan_file"
  if [[ "$plan_context" != "$(cat "$PLAN_DIR/context")" ]]; then
    echo "The saved plan requires the same Terraform root path and S3 backend." >&2
    exit 1
  fi
fi

account_id=$(aws sts get-caller-identity --query Account --output text)
if [[ "$account_id" != "$EXPECTED_ACCOUNT_ID" ]]; then
  echo "Unexpected AWS account: $account_id" >&2
  exit 1
fi

if ! aws s3api head-object --bucket "$BACKEND_BUCKET" --key "$PROD_TF_BACKEND_KEY" \
    --region "$BACKEND_REGION" >/dev/null; then
  echo "Could not read the configured production Terraform state object." >&2
  exit 1
fi

install_dir=$(mktemp -d)
trap 'rm -rf "$install_dir"' EXIT
terraform_zip="terraform_${TERRAFORM_VERSION}_linux_amd64.zip"
checksums="terraform_${TERRAFORM_VERSION}_SHA256SUMS"
release_url="https://releases.hashicorp.com/terraform/$TERRAFORM_VERSION"
(
  cd "$install_dir"
  curl -fsSLO "$release_url/$terraform_zip"
  curl -fsSLO "$release_url/$checksums"
  grep -F "  $terraform_zip" "$checksums" | sha256sum -c -
  unzip -q "$terraform_zip" terraform
)
export PATH="$install_dir:$PATH"

cd "$tf_root"
terraform init -input=false -no-color -reconfigure -lockfile=readonly \
  -backend-config="bucket=$BACKEND_BUCKET" \
  -backend-config="key=$PROD_TF_BACKEND_KEY" \
  -backend-config="region=$BACKEND_REGION" \
  -backend-config="encrypt=true"

case "$action" in
  plan)
    target_module=$3
    if [[ ! -s "$PROD_TFVARS" ]]; then
      echo "The production Terraform inputs file is missing or empty." >&2
      exit 1
    fi
    if [[ "${PROD_VMX3_LAYER_S3_URI:-}" != s3://*/* ]]; then
      echo "Set PROD_VMX3_LAYER_S3_URI to the S3 location of the voicemail layer ZIP." >&2
      exit 1
    fi

    layer_zip=metadata/voicemail/vmx3-python-layer.zip
    mkdir -p "$(dirname "$layer_zip")" "$PLAN_DIR/packages"
    aws s3 cp "$PROD_VMX3_LAYER_S3_URI" "$layer_zip" --only-show-errors
    test -s "$layer_zip"

    terraform validate -no-color
    plan_args=(-input=false -no-color -lock-timeout=300s "-var-file=$PROD_TFVARS"
      "-var=prod_us_account_id=$EXPECTED_ACCOUNT_ID" "-out=$plan_file")
    if [[ "$target_module" != all ]]; then
      plan_args+=("-target=module.$target_module")
    fi
    terraform plan "${plan_args[@]}"

    printf '%s\n' "$plan_context" > "$PLAN_DIR/context"
    (
      # The archive provider can write packages under either the root or a child module.
      cd "$repo_root"
      find "environments/$environment/metadata" modules-prod -type f -name '*.zip' \
        -exec cp --parents -t "$PLAN_DIR/packages" {} +
    )
    ;;
  apply)
    cp -a "$PLAN_DIR/packages/." "$repo_root/"
    terraform apply -input=false -no-color -lock-timeout=300s "$plan_file"
    ;;
  *)
    echo "Unsupported Terraform action: $action" >&2
    exit 1
    ;;
esac
