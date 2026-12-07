#!/usr/bin/env bash
set -euo pipefail
umask 077

operation=${1:?Specify plan or apply}
case "$operation" in
  plan|apply) ;;
  *) echo 'Specify plan or apply.' >&2; exit 1 ;;
esac

export TARGET_ENVIRONMENT=prod-us
export AWS_REGION=us-east-1 AWS_DEFAULT_REGION=us-east-1
export EXPECTED_AWS_ACCOUNT_ID=142737100710
export TF_IN_AUTOMATION=true PROD_US_BULK=true
export TF_MODULE_DIRECTORY=modules-prod
export TF_PLUGIN_CACHE_DIR="$AGENT_TEMPDIRECTORY/terraform-plugin-cache"

mkdir -p "$ARTIFACT_ROOT" "$TF_PLUGIN_CACHE_DIR"
manifest="$ARTIFACT_ROOT/planned-modules.tsv"
summary="$ARTIFACT_ROOT/summary.md"

stage_module() {
  export TARGET_MODULE="$1" TF_BACKEND_KEY="$2"
  export TF_ROOT="environments/.prod-us-all-$TARGET_MODULE"
  export PLAN_ARTIFACT_DIR="$ARTIFACT_ROOT/$TARGET_MODULE"
  export DEFAULT_PROD_US_TF_INPUTS_S3_URI="s3://$TF_BACKEND_BUCKET/prod-us/"
  export DEFAULT_PROD_US_TF_INPUTS_FALLBACK_S3_URI="s3://$TF_BACKEND_BUCKET/${TF_BACKEND_KEY%/terraform.tfstate}/"
  mkdir -p "$PLAN_ARTIFACT_DIR"
  test ! -e "$TF_ROOT"
  cp -a environments/prod-us "$TF_ROOT"
}

# Resolve state ownership before planning or applying. Each module has one
# backend, and a backend can only appear once in a bulk run.
targets=$(python3 - "$operation" "$manifest" <<'PY'
import json
import os
from pathlib import Path
import re
import sys

operation, manifest = sys.argv[1:]
module_pattern = re.compile(r'^module "([a-zA-Z0-9_-]+)"\s*\{', re.MULTILINE)
modules = sorted({
    name
    for path in Path("environments/prod-us").glob("*.tf")
    for name in module_pattern.findall(path.read_text(encoding="utf-8"))
})
if not modules:
    raise SystemExit("No prod-us root modules were found.")

if operation == "plan":
    configured = os.environ.get("PROD_US_STATE_KEYS_JSON", "")
    if not configured or configured == "$(PROD_US_STATE_KEYS_JSON)":
        configured = "{}"
    overrides = json.loads(configured)
    if not isinstance(overrides, dict) or overrides.keys() - set(modules):
        raise SystemExit("PROD_US_STATE_KEYS_JSON must map prod-us modules to S3 state keys.")
    targets = [
        (module, overrides.get(module, (
            "prod-us/terraform.tfstate" if module == "prod_lambda_core_security_group"
            else f"terraform-state/prod/us-east-1/{module}/terraform.tfstate"
        )))
        for module in modules
    ]
else:
    targets = [
        line.split("\t")
        for line in Path(manifest).read_text(encoding="utf-8").splitlines()
    ]
    if not targets or any(len(fields) != 2 for fields in targets):
        raise SystemExit("The saved plan manifest is missing or invalid.")

seen_modules, seen_keys = set(), set()
for module, key in targets:
    if module not in modules or module in seen_modules:
        raise SystemExit(f"Unknown or repeated module: {module}")
    if (
        not isinstance(key, str)
        or not re.fullmatch(r"prod-us/terraform\.tfstate|terraform-state/prod/us-east-1/[a-zA-Z0-9_-]+/terraform\.tfstate", key)
        or key in seen_keys
    ):
        raise SystemExit(f"Invalid or reused state key for {module}.")
    seen_modules.add(module)
    seen_keys.add(key)
for module, key in targets:
    print(f"{module}\t{key}")
PY
)

if [[ "$operation" == apply ]]; then
  while IFS=$'\t' read -r module key; do
    echo "Applying the reviewed plan for $module."
    stage_module "$module" "$key"
    bash scripts/prod-terraform-apply.sh </dev/null
  done <<< "$targets"
  exit 0
fi

plan_json=$(mktemp)
trap 'rm -f -- "$plan_json"' EXIT
: > "$manifest"
printf '# prod-us bulk plan\n\n' > "$summary"

while IFS=$'\t' read -r module key; do
  echo "Planning $module."
  stage_module "$module" "$key"
  status=0
  bash scripts/prod-terraform-plan.sh </dev/null || status=$?
  if (( status == 42 )) && [[ -s "$PLAN_ARTIFACT_DIR/skip-reason" ]]; then
    printf -- '- %s skipped. %s\n' "$module" "$(<"$PLAN_ARTIFACT_DIR/skip-reason")" >> "$summary"
    continue
  elif (( status != 0 )); then
    exit "$status"
  fi

  # The saved plan must only change resources owned by this module. A
  # targeted Terraform plan can otherwise create or change dependencies.
  terraform -chdir="$TF_ROOT" show -json "$PLAN_ARTIFACT_DIR/tfplan" > "$plan_json"
  status=0
  python3 - "$plan_json" "$module" <<'PY' || status=$?
import json
from pathlib import Path
import sys

source, module = sys.argv[1:]
plan = json.loads(Path(source).read_text(encoding="utf-8"))
prefix = f"module.{module}"
for resource in plan.get("resource_changes", []):
    change = resource["change"]
    if resource["mode"] != "managed" or resource["address"].startswith((prefix + ".", prefix + "[")):
        continue
    if change["actions"] != ["no-op"] or resource.get("previous_address") or change.get("importing"):
        print(f"Out-of-scope change: {resource['address']}", file=sys.stderr)
        raise SystemExit(42)
PY
  if (( status == 42 )); then
    rm -f -- "$PLAN_ARTIFACT_DIR/tfplan"
    printf -- '- %s skipped. The plan would change a resource outside the module.\n' "$module" >> "$summary"
  elif (( status != 0 )); then
    exit "$status"
  else
    printf '%s\t%s\n' "$module" "$key" >> "$manifest"
    printf -- '- %s has a saved plan.\n' "$module" >> "$summary"
  fi
done <<< "$targets"

has_plans=false
if [[ -s "$manifest" ]]; then
  has_plans=true
else
  printf '\nNo modules have an eligible plan.\n' >> "$summary"
fi
echo "##vso[task.uploadsummary]$summary"
echo "##vso[task.setvariable variable=hasPlans;isOutput=true]$has_plans"
