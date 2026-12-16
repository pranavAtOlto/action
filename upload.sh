#!/usr/bin/env bash
# Uploads one build to Olto. Auth is the GitHub OIDC token: no secrets.
set -uo pipefail
fail() { if [ "$FAIL" = "true" ]; then echo "::error::Olto: $1"; exit 1; else echo "::warning::Olto: $1"; exit 0; fi; }
# Olto accepts each OIDC token once, so every call gets a new one.
token() { curl -fsS -H "Authorization: bearer $ACTIONS_ID_TOKEN_REQUEST_TOKEN" "$ACTIONS_ID_TOKEN_REQUEST_URL&audience=olto" | jq -er .value; }

[ -n "${ACTIONS_ID_TOKEN_REQUEST_URL:-}" ] || fail "no OIDC token. Add 'permissions: id-token: write' to the job."
[ -d "$INPUT_PATH" ] || fail "'$INPUT_PATH' is not a folder. Set 'path' to the build output."

ART=$(mktemp -d)/build.tar.gz
tar -czf "$ART" -C "$INPUT_PATH" . || fail "could not pack $INPUT_PATH."
SIZE=$(stat -c %s "$ART")
BODY=$(jq -nc --argjson size "$SIZE" --arg app "$APP_PATH" '{size: $size} + (if $app == "" then {} else {appPath: $app} end)')

TOKEN=$(token) || fail "could not get an OIDC token."
START=$(curl -fsS -X POST "$API/ci/v1/uploads" -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' -d "$BODY") \
  || fail "Olto refused the upload. Is this repo connected to Olto, with an environment for this app?"
ID=$(jq -r .id <<<"$START"); URL=$(jq -r .uploadUrl <<<"$START")

curl -fsS --retry 3 -X PUT -T "$ART" "$URL" >/dev/null || fail "upload failed."
TOKEN=$(token) || fail "could not get an OIDC token."
curl -fsS -X POST "$API/ci/v1/uploads/$ID/complete" -H "Authorization: Bearer $TOKEN" >/dev/null || fail "could not complete the upload."

echo "upload-id=$ID" >> "$GITHUB_OUTPUT"
echo "Olto: uploaded the build for ${GITHUB_SHA:0:7} ($SIZE bytes)." | tee -a "$GITHUB_STEP_SUMMARY"
