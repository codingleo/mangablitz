#!/usr/bin/env bash
# add-bjshare-indexer.sh — add BJ-Share (pt-BR private tracker) to Prowlarr.
#
# BJ-Share uses Prowlarr's built-in Cardigann definition `bjshare` (cookie login).
# Categories we care about: Mangás (5), HQs (12), E-Books (10), Audiobook (11), Revistas (9).
#
# Before running:
#   1. On bj-share.info: Configurações → Agrupamento dos torrents → Desativar → Salvar.
#      (Prowlarr cannot parse grouped results.)
#   2. Copy your full Cookie header from a logged-in browser tab
#      (DevTools → Network → any bj-share.info request → Request Headers → cookie).
#
# Usage (on the Pi, stack up):
#   ./scripts/add-bjshare-indexer.sh '<cookie string>'
#   BJSHARE_COOKIE='...' ./scripts/add-bjshare-indexer.sh
#
# Re-running with a new cookie updates the existing indexer (cookies expire).
set -euo pipefail
cd "$(dirname "$0")/.."

COOKIE="${1:-${BJSHARE_COOKIE:-}}"
if [[ -z "${COOKIE}" ]]; then
  echo "Usage: $0 '<cookie string from a logged-in bj-share.info session>'"
  exit 1
fi

KEY="$(grep -oP '(?<=<ApiKey>)[^<]+' config/prowlarr/config.xml)"
if [[ -z "${KEY}" ]]; then
  echo "ERROR: Prowlarr API key not found (is the stack up?)"
  exit 1
fi

PROWLARR="http://localhost:9696"
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT

api() { curl -s -H "X-Api-Key: ${KEY}" -H 'Content-Type: application/json' "$@"; }

api "${PROWLARR}/api/v1/indexer" > "${TMP}/indexers.json"
EXISTING_ID=$(python3 - "${TMP}/indexers.json" <<'PY'
import json, sys
for i in json.load(open(sys.argv[1])):
    if i.get('definitionName') == 'bjshare':
        print(i['id']); break
PY
)

if [[ -n "${EXISTING_ID}" ]]; then
  echo "BJ-Share already in Prowlarr (id ${EXISTING_ID}) — updating cookie."
  api "${PROWLARR}/api/v1/indexer/${EXISTING_ID}" > "${TMP}/base.json"
  METHOD=PUT
  URL="${PROWLARR}/api/v1/indexer/${EXISTING_ID}"
else
  api "${PROWLARR}/api/v1/indexer/schema" > "${TMP}/schema.json"
  python3 - "${TMP}/schema.json" <<'PY' > "${TMP}/base.json"
import json, sys
schema = next((s for s in json.load(open(sys.argv[1]))
               if s.get('definitionName') == 'bjshare'), None)
if schema is None:
    sys.exit("ERROR: 'bjshare' definition not in Prowlarr schema — update Prowlarr / indexer definitions.")
schema['name'] = 'BJ-Share'
schema['enable'] = True
schema['appProfileId'] = 1
print(json.dumps(schema))
PY
  METHOD=POST
  URL="${PROWLARR}/api/v1/indexer"
fi

# Cookie goes in via env, not argv, so it doesn't show up in `ps`.
BJ_COOKIE="${COOKIE}" python3 - "${TMP}/base.json" <<'PY' > "${TMP}/body.json"
import json, os, sys
body = json.load(open(sys.argv[1]))
for f in body['fields']:
    if f['name'] == 'cookie':
        f['value'] = os.environ['BJ_COOKIE']
print(json.dumps(body))
PY

code=$(curl -s -o "${TMP}/resp.json" -w '%{http_code}' -X "${METHOD}" \
  -H "X-Api-Key: ${KEY}" -H 'Content-Type: application/json' \
  "${URL}" -d @"${TMP}/body.json")

if [[ ! "${code}" =~ ^2 ]]; then
  echo "FAILED (HTTP ${code}):"
  cat "${TMP}/resp.json"
  echo
  echo "Common causes: expired/incomplete cookie, or torrent grouping still enabled on BJ-Share."
  exit 1
fi

echo "BJ-Share indexer saved (HTTP ${code})."
bash "$(dirname "$0")/wire-lazylibrarian-bjshare.sh"
