#!/usr/bin/env bash
# add-mam-indexer.sh — add MyAnonamouse to Prowlarr (requires mamId cookie).
#
# Get mamId: MAM Preferences → Security → View IP locked session cookie
# (NOT the uid/mbsc browser cookies). See docs/PI-BOOTSTRAP.md § MAM.
#
# Usage (on the Pi, stack up):
#   ./scripts/add-mam-indexer.sh '<mamId>'
#   MAM_ID=... ./scripts/add-mam-indexer.sh
set -euo pipefail
cd "$(dirname "$0")/.."

MAM_ID="${1:-${MAM_ID:-}}"
if [[ -z "${MAM_ID}" ]]; then
  echo "Usage: $0 <mamId>"
  echo "Get mamId from your MAM browser session cookie after logging in."
  exit 1
fi

KEY="$(grep -oP '(?<=<ApiKey>)[^<]+' config/prowlarr/config.xml)"
if [[ -z "${KEY}" ]]; then
  echo "ERROR: Prowlarr API key not found (is the stack up?)"
  exit 1
fi

api() { curl -s -H "X-Api-Key: ${KEY}" -H 'Content-Type: application/json' "$@"; }

# Skip if MAM already present
if api "http://localhost:9696/api/v1/indexer" | python3 -c "
import sys, json
sys.exit(0 if any(i.get('implementation')=='MyAnonamouse' for i in json.load(sys.stdin)) else 1)
"; then
  echo "MyAnonamouse indexer already exists in Prowlarr."
  exit 0
fi

api "http://localhost:9696/api/v1/indexer/schema" > /tmp/mam_schema.json
python3 - "${MAM_ID}" <<'PY' > /tmp/mam_body.json
import json, sys
mam_id = sys.argv[1]
schema = next(s for s in json.load(open('/tmp/mam_schema.json'))
              if s.get('implementation') == 'MyAnonamouse')
for f in schema['fields']:
    if f['name'] == 'mamId':
        f['value'] = mam_id
schema['name'] = 'MyAnonamouse'
schema['enable'] = True
schema['appProfileId'] = 1
print(json.dumps(schema))
PY

code=$(curl -s -o /tmp/mam_resp.json -w '%{http_code}' -X POST \
  -H "X-Api-Key: ${KEY}" -H 'Content-Type: application/json' \
  "http://localhost:9696/api/v1/indexer" -d @/tmp/mam_body.json)

if [[ "${code}" =~ ^2 ]]; then
  echo "MyAnonamouse indexer created (HTTP ${code})."
  MAM_IDX=$(api "http://localhost:9696/api/v1/indexer" | python3 -c "
import sys, json
for i in json.load(sys.stdin):
    if i.get('implementation') == 'MyAnonamouse':
        print(i['id']); break
")
  if [[ -n "${MAM_IDX}" ]]; then
    python3 - "${MAM_IDX}" <<'PY'
import sys
from configparser import ConfigParser
from pathlib import Path
idx = sys.argv[1]
p = Path('config/lazylibrarian/config.ini')
cfg = ConfigParser()
cfg.read(p)
sec = 'Torznab_0'
if not cfg.has_section(sec):
    cfg.add_section(sec)
    cfg.set(sec, 'dispname', 'MyAnonamouse (via Prowlarr)')
    cfg.set(sec, 'enabled', 'True')
    key = Path('config/prowlarr/config.xml').read_text()
    import re
    api = re.search(r'<ApiKey>([^<]+)', key).group(1)
    cfg.set(sec, 'api', api)
    cfg.set(sec, 'categories', '7020,100014,3030,100013')
cfg.set(sec, 'host', f'http://prowlarr:9696/{idx}/api')
with p.open('w') as f:
    cfg.write(f)
print(f'LazyLibrarian Torznab_0 -> indexer id {idx}')
PY
    docker compose restart lazylibrarian >/dev/null 2>&1 || true
  fi
else
  echo "FAILED (HTTP ${code}):"
  cat /tmp/mam_resp.json
  exit 1
fi

rm -f /tmp/mam_schema.json /tmp/mam_body.json /tmp/mam_resp.json
