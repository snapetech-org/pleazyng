#!/usr/bin/env bash
set -euo pipefail

origin=https://billing.pleazyng.app
require_status() {
  local expected="$1" route="$2" method="${3:-GET}" code
  code="$(curl --silent --show-error --max-time 10 --proto '=https' \
    --request "$method" --output /dev/null --write-out '%{http_code}' "$origin$route")"
  if [[ "$code" != "$expected" ]]; then
    printf 'Billing ingress %s %s returned %s, expected %s\n' "$method" "$route" "$code" "$expected" >&2
    return 1
  fi
}

require_status 200 /health
for path in / /relay /logs /posters /oauth /account/v1/gift /account/v1/microsoft-ticket /debug/pprof; do
  require_status 404 "$path"
done
require_status 404 /account/v1/gift POST
require_status 404 /account/v1/gift-reissue POST
if (($#)); then
  capability_response="$(mktemp)"
  trap 'rm -f "$capability_response"' EXIT
fi
for store in "$@"; do
  case "$store" in
    apple|play|amazon|lg|samsung|microsoft|roku) ;;
    *) printf 'Unsupported store: %s\n' "$store" >&2; exit 2 ;;
  esac
  status="$(curl --silent --show-error --max-time 10 --proto '=https' \
    --output "$capability_response" --write-out '%{http_code}' \
    "$origin/account/v1/capabilities?store=$store" || true)"
  if [[ "$status" != 200 ]]; then
    printf 'Billing store capability for %s returned HTTP %s.\n' "$store" "$status" >&2
    exit 1
  fi
  if ! python3 - "$capability_response" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as response:
    data = json.load(response)
sys.exit(0 if data.get("available") is True else 1)
PY
  then
    printf 'Billing reports store capability unavailable for %s.\n' "$store" >&2
    exit 1
  fi
done
printf 'Billing ingress passed the public route checks.\n'
