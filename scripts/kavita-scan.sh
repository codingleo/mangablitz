#!/usr/bin/env bash
# kavita-scan.sh — trigger a full Kavita library scan via API.
#
# Kavita does NOT auto-import from LazyLibrarian, Suwayomi, or Kapowarr.
# After downloads land in data/media/*, run this (or scan in the UI).
#
# Usage:
#   KAVITA_PASS='your-kavita-password' ./scripts/kavita-scan.sh
#   KAVITA_PASS=... ./scripts/kavita-scan.sh --force   # force full rescan
#
# Env:
#   KAVITA_URL   default http://localhost:${KAVITA_PORT:-5000}
#   KAVITA_USER  default admin
#   KAVITA_PASS  required (not stored in repo)
set -euo pipefail
cd "$(dirname "$0")/.."

# shellcheck disable=SC1091
[[ -f .env ]] && source .env

KAVITA_URL="${KAVITA_URL:-http://localhost:${KAVITA_PORT:-5000}}"
KAVITA_USER="${KAVITA_USER:-admin}"
KAVITA_PASS="${KAVITA_PASS:-}"
FORCE=false

for arg in "$@"; do
  case "$arg" in
    --force) FORCE=true ;;
    -h|--help)
      echo "Usage: KAVITA_PASS=... $0 [--force]"
      exit 0
      ;;
  esac
done

if [[ -z "${KAVITA_PASS}" ]]; then
  echo "ERROR: set KAVITA_PASS (your Kavita admin password)."
  echo "Example: KAVITA_PASS='...' $0"
  exit 1
fi

login_body=$(mktemp)
login_headers=$(mktemp)
trap 'rm -f "$login_body" "$login_headers"' EXIT

http_code=$(curl -sS -o "$login_body" -D "$login_headers" -w '%{http_code}' \
  -X POST "${KAVITA_URL}/api/Account/login" \
  -H 'Content-Type: application/json' \
  -d "$(KAVITA_USER="$KAVITA_USER" KAVITA_PASS="$KAVITA_PASS" python3 -c 'import json,os; print(json.dumps({"username":os.environ["KAVITA_USER"],"password":os.environ["KAVITA_PASS"]}))')")

if [[ "${http_code}" != "200" ]]; then
  echo "Login failed (HTTP ${http_code}): $(cat "$login_body")"
  exit 1
fi

token=""
if grep -qi '^authorization:' "$login_headers"; then
  token=$(grep -i '^authorization:' "$login_headers" | head -1 | sed 's/^[^:]*:[[:space:]]*//;s/\r$//')
fi
if [[ -z "${token}" ]]; then
  token=$(python3 -c "
import json, sys
d = json.load(open('$login_body'))
print(d.get('token', ''))
" 2>/dev/null || true)
fi
if [[ -z "${token}" ]]; then
  echo "Login OK but could not read JWT from response."
  exit 1
fi

scan_url="${KAVITA_URL}/api/Library/scan-all?force=${FORCE}"
scan_code=$(curl -sS -o /dev/null -w '%{http_code}' \
  -X POST "$scan_url" \
  -H "Authorization: Bearer ${token}" \
  -H 'Content-Type: application/json' \
  -d '')

if [[ "${scan_code}" =~ ^2 ]]; then
  echo "Kavita scan-all queued (HTTP ${scan_code}, force=${FORCE})."
  echo "Large libraries take several minutes — refresh the UI to see new titles."
else
  echo "scan-all failed (HTTP ${scan_code})"
  exit 1
fi
