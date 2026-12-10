#!/usr/bin/env bash
# Local helper for Connected Accounts Sandbox testing (Affirm.js / iOS SDK path).
# It does the merchant server's part of the returning-customer flow, which needs the private key.
#
# Settings: the Affirm API host the merchant is on, and the merchant's public and private API keys
# from Mordor. Never commit them.
#   Set AFFIRM_CA_HOST, AFFIRM_PUBLIC_KEY, and AFFIRM_PRIVATE_KEY, or leave them unset and the script
#   asks for them (the private key is not echoed). Asking keeps the keys out of your shell history.
#   Use the same public key and environment as the Example app's Connected Accounts screen.
#
# Flow on the Example app's Connected Accounts screen:
#   1. Link the customer: leave Session code empty, tap Checkout, check
#      "Keep me logged in to checkout faster", and enter PIN 123456. Close checkout once signed in.
#   2. Sign out: tap "Clear sessions & cookies".
#   3. Get a code challenge (made by the SDK): tap "Get code challenge", then "Copy".
#   4. Get a session code: run this script with the account linking ID and the challenge.
#        ./scripts/connected-accounts-get-session.sh <account_linking_id> <code_challenge>
#   5. Accelerated checkout: paste the session code into Session code and tap Checkout
#      within 60 seconds. Checkout should skip the phone number screen.

set -euo pipefail

ACCOUNT_LINKING_ID="${1:-}"
CODE_CHALLENGE="${2:-}"

fail() {
  echo "error: $*" >&2
  exit 1
}

if [[ -z "$ACCOUNT_LINKING_ID" || -z "$CODE_CHALLENGE" ]]; then
  echo "usage: $0 <account_linking_id> <code_challenge>" >&2
  exit 1
fi
# Checked before any exchange: each exchange rotates the refresh token, so a bad challenge would waste one.
[[ "$CODE_CHALLENGE" =~ ^[A-Za-z0-9_-]{43}$ ]] \
  || fail "the code challenge must be the 43-character value from \"Get code challenge\""

HOST="${AFFIRM_CA_HOST:-}"
PUBLIC_KEY="${AFFIRM_PUBLIC_KEY:-}"
PRIVATE_KEY="${AFFIRM_PRIVATE_KEY:-}"
if [[ -z "$HOST" || -z "$PUBLIC_KEY" || -z "$PRIVATE_KEY" ]] && [[ ! -t 0 ]]; then
  fail "set AFFIRM_CA_HOST, AFFIRM_PUBLIC_KEY, and AFFIRM_PRIVATE_KEY, or run the script in a terminal to enter them"
fi
if [[ -z "$HOST" ]]; then
  read -r -p "Affirm API host (for example https://sandbox.affirm.com): " HOST
fi
HOST="${HOST%/}"
[[ "$HOST" =~ ^https://[A-Za-z0-9.-]+$ ]] || fail "AFFIRM_CA_HOST must be an https:// host with no path, such as https://sandbox.affirm.com"
if [[ -z "$PUBLIC_KEY" ]]; then
  read -r -p "Affirm public API key: " PUBLIC_KEY
fi
if [[ -z "$PRIVATE_KEY" ]]; then
  read -r -s -p "Affirm private API key: " PRIVATE_KEY
  echo >&2
fi

validate_key() {
  local name=$1 value=$2
  [[ -n "$value" ]] || fail "$name is empty"
  [[ "$value" =~ ^[A-Za-z0-9]+$ ]] || fail "$name must contain only letters and digits; check for spaces or quotes"
}
validate_key AFFIRM_PUBLIC_KEY "$PUBLIC_KEY"
validate_key AFFIRM_PRIVATE_KEY "$PRIVATE_KEY"
[[ "$PUBLIC_KEY" != "$PRIVATE_KEY" ]] || fail "AFFIRM_PUBLIC_KEY and AFFIRM_PRIVATE_KEY are the same key"

# Posts JSON with the key pair and sets RESPONSE_STATUS and RESPONSE_BODY.
# The key pair goes to curl through a config file descriptor, not argv, so `ps` can't show it.
affirm_post() {
  local path=$1 body=$2 response
  response=$(curl -sS -w $'\n%{http_code}' -X POST "$HOST$path" \
    --config <(printf 'user = "%s:%s"\n' "$PUBLIC_KEY" "$PRIVATE_KEY") \
    -H "Content-Type: application/json" \
    -d "$body") || fail "could not reach $HOST"
  RESPONSE_STATUS=${response##*$'\n'}
  RESPONSE_BODY=${response%$'\n'*}
  echo "HTTP $RESPONSE_STATUS"
  echo "$RESPONSE_BODY" | python3 -m json.tool 2>/dev/null || echo "$RESPONSE_BODY"
  if [[ "$RESPONSE_STATUS" == 401 ]] && [[ "$RESPONSE_BODY" == *api-key-pair* ]]; then
    fail "Affirm rejected the key pair; check that both keys belong to the same merchant on $HOST"
  fi
}

json_field() {
  python3 -c 'import json, sys
try:
    print(json.loads(sys.argv[2]).get(sys.argv[1]) or "")
except ValueError:
    print("")' "$1" "$2"
}

echo "==> [1/3] Look up the refresh token for $ACCOUNT_LINKING_ID (POST /api/pba/v1/oauth/token/lookup)"
affirm_post /api/pba/v1/oauth/token/lookup "{\"id\":\"${ACCOUNT_LINKING_ID}\",\"type\":\"account_linking\"}"
[[ "$RESPONSE_STATUS" != 404 ]] || fail "no refresh token for $ACCOUNT_LINKING_ID; link the customer first (flow step 1)"
refresh_token=$(json_field refresh_token "$RESPONSE_BODY")
[[ -n "$refresh_token" ]] || fail "no refresh_token in the lookup response"

echo "==> [2/3] Exchange the refresh token for an access token (POST /api/pba/v1/oauth/token)"
affirm_post /api/pba/v1/oauth/token "{\"grant_type\":\"refresh_token\",\"refresh_token\":\"${refresh_token}\"}"
access_token=$(json_field access_token "$RESPONSE_BODY")
[[ -n "$access_token" ]] || fail "no access_token; an unauthorized refresh token was revoked or already used, so link the customer again"

echo "==> [3/3] Exchange the access token and code challenge for a session code (POST /api/pba/v1/oauth/session)"
affirm_post /api/pba/v1/oauth/session "{\"access_token\":\"${access_token}\",\"code_challenge\":\"${CODE_CHALLENGE}\"}"
session_code=$(json_field session_code "$RESPONSE_BODY")
[[ -n "$session_code" ]] || fail "no session_code"

echo ""
echo "Session code (flow step 5: paste it into Session code and tap Checkout within 60 seconds):"
echo "$session_code"
