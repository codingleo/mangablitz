#!/usr/bin/env bash
# wire-lazylibrarian-mam.sh — point LazyLibrarian Torznab at Prowlarr's MyAnonamouse indexer.
#
# Safe to re-run. Also sets book-search scheduler + Torznab categories so wanted
# books actually query MAM (not Nyaa or another Prowlarr indexer).
#
# Usage (on the Pi, stack up):
#   ./scripts/wire-lazylibrarian-mam.sh
set -euo pipefail
cd "$(dirname "$0")/.."

KEY="$(grep -oP '(?<=<ApiKey>)[^<]+' config/prowlarr/config.xml)"
if [[ -z "${KEY}" ]]; then
  echo "ERROR: Prowlarr API key not found"
  exit 1
fi

MAM_IDX=$(curl -s -H "X-Api-Key: ${KEY}" http://localhost:9696/api/v1/indexer | python3 -c "
import sys, json
for i in json.load(sys.stdin):
    if i.get('implementation') == 'MyAnonamouse':
        print(i['id']); break
")

if [[ -z "${MAM_IDX}" ]]; then
  echo "ERROR: MyAnonamouse indexer not found in Prowlarr. Run add-mam-indexer.sh first."
  exit 1
fi

# LazyLibrarian rewrites config.ini on shutdown — edit only while it is stopped.
docker compose stop lazylibrarian >/dev/null
trap 'docker compose start lazylibrarian >/dev/null' EXIT

python3 - "${MAM_IDX}" "${KEY}" <<'PY'
import re
import sys
from configparser import ConfigParser
from pathlib import Path

idx, api_key = sys.argv[1], sys.argv[2]
p = Path("config/lazylibrarian/config.ini")
cfg = ConfigParser()
cfg.read(p)

sec = "Torznab_0"
if not cfg.has_section(sec):
    cfg.add_section(sec)

cfg.set(sec, "dispname", "MyAnonamouse (Prowlarr)")
cfg.set(sec, "enabled", "True")
cfg.set(sec, "host", f"http://prowlarr:9696/{idx}/api")
cfg.set(sec, "api", api_key)
cfg.set(sec, "generalsearch", "search")
cfg.set(sec, "booksearch", "book")
cfg.set(sec, "magsearch", "")
cfg.set(sec, "audiosearch", "")
cfg.set(sec, "bookcat", "7020,3030,7030,100013,100014")
cfg.set(sec, "magcat", "7010")
cfg.set(sec, "audiocat", "3030")
cfg.set(sec, "extended", "1")
cfg.set(sec, "dlpriority", "0")
cfg.set(sec, "dltypes", "A,E")
cfg.set(sec, "manual", "False")
cfg.set(sec, "apilimit", "0")

scan = "SearchScan"
if not cfg.has_section(scan):
    cfg.add_section(scan)
cfg.set(scan, "SEARCH_BOOKINTERVAL", "60")
cfg.set(scan, "SCAN_INTERVAL", "10")

with p.open("w") as f:
    cfg.write(f)
print(f"Torznab_0 -> http://prowlarr:9696/{idx}/api (MyAnonamouse)")
print("SearchScan: SEARCH_BOOKINTERVAL=60, SCAN_INTERVAL=10")
PY

echo "LazyLibrarian restarting."
echo "Next: LazyLibrarian → Manage → Wanted → Search (or wait ~60 min for scheduled search)."
