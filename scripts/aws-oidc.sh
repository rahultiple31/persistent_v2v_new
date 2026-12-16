#!/usr/bin/env bash
set -euo pipefail

: "${AWS_OIDC_ROLE_ARN:?Configure AWS_DEV_OIDC_ROLE_ARN}"
: "${SYSTEM_ACCESSTOKEN:?System.AccessToken is required}"
: "${SYSTEM_OIDCREQUESTURI:?System.OidcRequestUri is required}"
if [[ "$AWS_OIDC_ROLE_ARN" == \$\(* ]]; then
  echo "AWS_DEV_OIDC_ROLE_ARN is not configured" >&2
  exit 1
fi
oidc_response="$(curl --fail --silent --show-error -X POST \
  -H "Authorization: Bearer $SYSTEM_ACCESSTOKEN" -H 'Content-Length: 0' \
  "${SYSTEM_OIDCREQUESTURI}?api-version=7.1-preview.1")"
AWS_WEB_IDENTITY_TOKEN_FILE="$(mktemp)"
export AWS_WEB_IDENTITY_TOKEN_FILE
jq -er '.oidcToken' <<< "$oidc_response" > "$AWS_WEB_IDENTITY_TOKEN_FILE"
chmod 600 "$AWS_WEB_IDENTITY_TOKEN_FILE"
export AWS_ROLE_ARN="$AWS_OIDC_ROLE_ARN"
export AWS_ROLE_SESSION_NAME="v2v-proxy-${BUILD_BUILDID:-local}"
export AWS_DEFAULT_REGION="${AWS_REGION:-us-east-1}"
trap 'rm -f "$AWS_WEB_IDENTITY_TOKEN_FILE"' EXIT

# Optional fixed session length. When AWS_SESSION_DURATION_SECONDS is set
# (pipelines/prod-us-deploy-all.yml sets it), exchange the OIDC token once with
# AssumeRoleWithWebIdentity --duration-seconds and export the temporary keys,
# so the AWS CLI and Terraform share one session of that length. The role's
# MaxSessionDuration must be at least this value. When it is not set (all other
# pipelines), nothing changes: the CLI and SDKs assume the role themselves.
if [[ -n "${AWS_SESSION_DURATION_SECONDS:-}" ]]; then
  if [[ ! "$AWS_SESSION_DURATION_SECONDS" =~ ^[0-9]+$ ]] ||
    (( AWS_SESSION_DURATION_SECONDS < 900 || AWS_SESSION_DURATION_SECONDS > 43200 )); then
    echo "AWS_SESSION_DURATION_SECONDS must be a whole number from 900 to 43200." >&2
    exit 1
  fi
  if ! session_credentials="$(aws sts assume-role-with-web-identity \
    --role-arn "$AWS_ROLE_ARN" \
    --role-session-name "$AWS_ROLE_SESSION_NAME" \
    --web-identity-token "file://$AWS_WEB_IDENTITY_TOKEN_FILE" \
    --duration-seconds "$AWS_SESSION_DURATION_SECONDS" \
    --query Credentials --output json --no-cli-pager)"; then
    echo "AssumeRoleWithWebIdentity failed. If the error mentions DurationSeconds, raise the role's MaxSessionDuration or lower AWS_SESSION_DURATION_SECONDS." >&2
    exit 1
  fi
  AWS_ACCESS_KEY_ID="$(jq -er '.AccessKeyId' <<< "$session_credentials")"
  AWS_SECRET_ACCESS_KEY="$(jq -er '.SecretAccessKey' <<< "$session_credentials")"
  AWS_SESSION_TOKEN="$(jq -er '.SessionToken' <<< "$session_credentials")"
  export AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
  echo "AWS session valid until $(jq -r '.Expiration' <<< "$session_credentials") (${AWS_SESSION_DURATION_SECONDS}s)."
  unset session_credentials oidc_response
  # Use only the keys above from here on. The token is no longer needed.
  rm -f "$AWS_WEB_IDENTITY_TOKEN_FILE"
  trap - EXIT
  unset AWS_ROLE_ARN AWS_WEB_IDENTITY_TOKEN_FILE AWS_ROLE_SESSION_NAME
fi
