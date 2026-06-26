#!/usr/bin/env bash
set -euo pipefail

# bootstrap-prowlarr.sh
# Reproducible Prowlarr provisioning + inventory. Safe to re-run (idempotent).
#
# - Prints the current download clients / indexers / proxies.
# - Ensures a qBittorrent download client exists (creates it from the API schema
#   if missing). Useful on a fresh install or as belt-and-suspenders alongside
#   the lift-and-shift config copy (see MIGRATION.md).
#
# Usage:
#   QBIT_USER=admin QBIT_PASS=yourpass [QBIT_HOST=qbittorrent] ./scripts/bootstrap-prowlarr.sh
#   (QBIT_HOST defaults to qbittorrent; use "gluetun" when running the VPN override.)
#
# Requires the stack to be up (Prowlarr reachable on :9696) and python3.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${SCRIPT_DIR}/.."

COMPOSE="docker compose"
PROWLARR_URL="${PROWLARR_URL:-http://localhost:9696}"
QBIT_HOST="${QBIT_HOST:-qbittorrent}"
QBIT_PORT="${QBIT_PORT:-8080}"
QBIT_USER="${QBIT_USER:-}"
QBIT_PASS="${QBIT_PASS:-}"

echo "==> Resolving Prowlarr API key"
KEY="$(${COMPOSE} exec -T prowlarr sh -c 'grep -oE "<ApiKey>[^<]+" /config/config.xml | sed "s/<ApiKey>//"' | tr -d '\r\n')"
if [[ -z "${KEY}" ]]; then echo "ERROR: could not read Prowlarr API key (is the stack up?)"; exit 1; fi

api() { curl -s -H "X-Api-Key: ${KEY}" -H 'Content-Type: application/json' "$@"; }

echo ""
echo "=== Inventory ==="
api "${PROWLARR_URL}/api/v1/downloadclient" > /tmp/mb_dc.json
api "${PROWLARR_URL}/api/v1/indexer"        > /tmp/mb_idx.json
api "${PROWLARR_URL}/api/v1/indexerproxy"   > /tmp/mb_px.json
python3 - "$QBIT_HOST" "$QBIT_PORT" <<'PY'
import json,sys
qhost,qport=sys.argv[1],sys.argv[2]
dc=json.load(open('/tmp/mb_dc.json'))
idx=json.load(open('/tmp/mb_idx.json'))
px=json.load(open('/tmp/mb_px.json'))
print("Download clients:")
for c in dc:
    f={x['name']:x.get('value') for x in c['fields']}
    print(f"  - {c['name']} ({c['implementation']}) {f.get('host')}:{f.get('port')} enabled={c['enable']}")
print("Indexers:")
for c in idx: print(f"  - {c['name']} [{c.get('protocol')}] enabled={c.get('enable')}")
print("Indexer proxies:")
for p in px: print(f"  - {p['name']} ({p['implementation']}) tags={p.get('tags')}")
has_qbit=any(c['implementation']=='QBittorrent' for c in dc)
open('/tmp/mb_hasqbit','w').write('1' if has_qbit else '0')
PY

HAS_QBIT="$(cat /tmp/mb_hasqbit 2>/dev/null || echo 0)"
echo ""
if [[ "${HAS_QBIT}" == "1" ]]; then
  echo "==> qBittorrent download client already present — nothing to create."
elif [[ -z "${QBIT_USER}" || -z "${QBIT_PASS}" ]]; then
  echo "==> No qBittorrent client found. Re-run with QBIT_USER=... QBIT_PASS=... to create one."
else
  echo "==> Creating qBittorrent download client (${QBIT_HOST}:${QBIT_PORT}) from schema"
  api "${PROWLARR_URL}/api/v1/downloadclient/schema" > /tmp/mb_schema.json
  python3 - "$QBIT_HOST" "$QBIT_PORT" "$QBIT_USER" "$QBIT_PASS" <<'PY' > /tmp/mb_body.json
import json,sys
host,port,user,pw=sys.argv[1],sys.argv[2],sys.argv[3],sys.argv[4]
schema=[s for s in json.load(open('/tmp/mb_schema.json')) if s['implementation']=='QBittorrent'][0]
vals={'host':host,'port':int(port),'username':user,'password':pw}
for f in schema['fields']:
    if f['name'] in vals: f['value']=vals[f['name']]
schema['name']='qBittorrent'; schema['enable']=True
print(json.dumps(schema))
PY
  code=$(curl -s -o /tmp/mb_resp.json -w '%{http_code}' -X POST -H "X-Api-Key: ${KEY}" \
        -H 'Content-Type: application/json' "${PROWLARR_URL}/api/v1/downloadclient" -d @/tmp/mb_body.json)
  if [[ "${code}" =~ ^2 ]]; then echo "    created (HTTP ${code})"; else echo "    FAILED (HTTP ${code}):"; cat /tmp/mb_resp.json; fi
fi

rm -f /tmp/mb_dc.json /tmp/mb_idx.json /tmp/mb_px.json /tmp/mb_hasqbit /tmp/mb_schema.json /tmp/mb_body.json /tmp/mb_resp.json
echo ""
echo "==> Done."
