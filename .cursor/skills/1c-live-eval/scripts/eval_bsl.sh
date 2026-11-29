#!/usr/bin/env bash
# Send a BSL snippet (first line must be //EVAL) to a test-runner HTTP endpoint and print the response.
# Usage: eval_bsl.sh <file.bsl | ->
# Requires: ONEC_EVAL_URL (full URL of the hooked HTTP service endpoint).
set -euo pipefail

if [[ -z "${ONEC_EVAL_URL:-}" ]]; then
  echo "ONEC_EVAL_URL is not set" >&2
  exit 2
fi

src="${1:--}"
if [[ "$src" != "-" && ! -f "$src" ]]; then
  echo "file not found: $src" >&2
  exit 2
fi

curl -sS --max-time "${ONEC_EVAL_TIMEOUT:-120}" \
  -X POST "$ONEC_EVAL_URL" \
  -H "Content-Type: text/plain; charset=utf-8" \
  --data-binary "@${src}"
echo
