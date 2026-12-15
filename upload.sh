#!/usr/bin/env bash
# Uploads one build to Olto. Auth is the GitHub OIDC token: no secrets.
set -uo pipefail
fail() { if [ "$FAIL" = "true" ]; then echo "::error::Olto: $1"; exit 1; else echo "::warning::Olto: $1"; exit 0; fi; }

[ -n "${ACTIONS_ID_TOKEN_REQUEST_URL:-}" ] || fail "no OIDC token. Add 'permissions: id-token: write' to the job."
[ -n "$INPUT_PATH" ] || [ -n "$INPUT_IMAGE" ] || fail "set 'path' or 'image'."

TOKEN=$(curl -fsS -H "Authorization: bearer $ACTIONS_ID_TOKEN_REQUEST_TOKEN" \
  "$ACTIONS_ID_TOKEN_REQUEST_URL&audience=olto" | jq -r .value) || fail "could not get an OIDC token."

ART=$(mktemp -d)/build.tar.gz
if [ -n "$INPUT_IMAGE" ]; then KIND=image; docker save "$INPUT_IMAGE" | gzip > "$ART" || fail "docker save failed."
else KIND=bundle; tar -czf "$ART" -C "$INPUT_PATH" . || fail "could not pack $INPUT_PATH."; fi
SIZE=$(stat -c %s "$ART"); DIGEST=sha256:$(sha256sum "$ART" | cut -d' ' -f1)

START=$(curl -fsS -X POST "$API/ci/v1/uploads" -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -d "{\"kind\":\"$KIND\",\"size\":$SIZE,\"digest\":\"$DIGEST\"}") || fail "Olto refused the upload. Is this repo connected to Olto?"
ID=$(jq -r .id <<<"$START"); URL=$(jq -r .uploadUrl <<<"$START")

curl -fsS --retry 3 -X PUT -T "$ART" "$URL" >/dev/null || fail "upload failed."
curl -fsS -X POST "$API/ci/v1/uploads/$ID/complete" -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -d "{\"runId\":\"$GITHUB_RUN_ID\",\"workflow\":\"$GITHUB_WORKFLOW_REF\"}" >/dev/null || fail "could not complete the upload."

echo "upload-id=$ID" >> "$GITHUB_OUTPUT"
echo "Olto: uploaded $KIND for ${GITHUB_SHA:0:7} ($SIZE bytes)." | tee -a "$GITHUB_STEP_SUMMARY"
