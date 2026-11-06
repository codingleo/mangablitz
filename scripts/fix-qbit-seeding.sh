#!/usr/bin/env bash
# fix-qbit-seeding.sh — MAM needs torrents seeding, not stuck in upload queue.
#
# Default qBittorrent limits (max_active_torrents=5) leave dozens of torrents in
# queuedUP with ratio 0 — MAM may throttle or block the account.
#
# Usage (on Pi, stack up): ./scripts/fix-qbit-seeding.sh
set -euo pipefail
cd "$(dirname "$0")/.."

QBIT_USER="$(grep -E '^qbittorrent_user' config/lazylibrarian/config.ini 2>/dev/null | cut -d= -f2 | tr -d ' ' || echo admin)"
QBIT_PASS="$(grep -E '^qbittorrent_pass' config/lazylibrarian/config.ini 2>/dev/null | cut -d= -f2 | sed 's/^ //' || true)"
if [[ -z "${QBIT_PASS}" ]]; then
  echo "ERROR: qbittorrent_pass not found in config/lazylibrarian/config.ini"
  exit 1
fi

AUTH="${QBIT_USER}:${QBIT_PASS}"
BASE="http://127.0.0.1:8080/api/v2"

curl -sf -u "${AUTH}" -X POST "${BASE}/app/setPreferences" \
  --data-urlencode 'json={"max_active_uploads":100,"max_active_torrents":100,"max_active_downloads":5,"dont_count_slow_torrents":true,"slow_torrent_ul_rate_threshold":1,"slow_torrent_dl_rate_threshold":1,"slow_torrent_inactive_timer":300}'

HASHES=$(curl -sf -u "${AUTH}" "${BASE}/torrents/info?filter=completed" | python3 -c "
import json, sys
print('|'.join(t['hash'] for t in json.load(sys.stdin)))
")

if [[ -n "${HASHES}" ]]; then
  curl -sf -u "${AUTH}" -X POST "${BASE}/torrents/setForceStart" \
    -d "hashes=${HASHES}" -d "value=true"
fi

python3 - "${AUTH}" "${BASE}" <<'PY'
import json, subprocess, sys
from collections import Counter

auth, base = sys.argv[1], sys.argv[2]
raw = subprocess.check_output(
    ["curl", "-sf", "-u", auth, f"{base}/torrents/info"], text=True
)
torrents = json.loads(raw)
states = dict(Counter(t["state"] for t in torrents))
ups = sum(t["upspeed"] for t in torrents)
print(f"Torrents: {len(torrents)} | states: {states} | upload: {ups} B/s")
queued = sum(1 for t in torrents if t["state"] == "queuedUP")
if queued:
    print(f"WARNING: {queued} torrents still queuedUP — rerun or check limits")
    sys.exit(1)
print("OK — no torrents stuck in upload queue")
PY
