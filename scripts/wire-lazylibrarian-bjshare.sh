#!/usr/bin/env bash
# wire-lazylibrarian-bjshare.sh — add Prowlarr's BJ-Share indexer to LazyLibrarian as an
# extra Torznab provider (alongside MAM in Torznab_0, which is left untouched).
#
# Covers ebooks, audiobooks, magazines and comics (HQs + Mangás). Safe to re-run: reuses
# the Torznab_N slot already named BJ-Share, otherwise takes the first free slot.
#
# Usage (on the Pi, stack up):
#   ./scripts/wire-lazylibrarian-bjshare.sh
set -euo pipefail
cd "$(dirname "$0")/.."

KEY="$(grep -oP '(?<=<ApiKey>)[^<]+' config/prowlarr/config.xml)"
if [[ -z "${KEY}" ]]; then
  echo "ERROR: Prowlarr API key not found"
  exit 1
fi

BJ_IDX=$(curl -s -H "X-Api-Key: ${KEY}" http://localhost:9696/api/v1/indexer | python3 -c "
import sys, json
for i in json.load(sys.stdin):
    if i.get('definitionName') == 'bjshare':
        print(i['id']); break
")

if [[ -z "${BJ_IDX}" ]]; then
  echo "ERROR: BJ-Share indexer not found in Prowlarr. Run add-bjshare-indexer.sh first."
  exit 1
fi

# LazyLibrarian rewrites config.ini on shutdown — edit only while it is stopped.
docker compose stop lazylibrarian >/dev/null
trap 'docker compose start lazylibrarian >/dev/null' EXIT

python3 - "${BJ_IDX}" "${KEY}" <<'PY'
import re
import sys
from configparser import ConfigParser
from pathlib import Path

idx, api_key = sys.argv[1], sys.argv[2]
p = Path("config/lazylibrarian/config.ini")
cfg = ConfigParser()
cfg.read(p)

slots = sorted(
    (int(m.group(1)), s) for s in cfg.sections()
    if (m := re.fullmatch(r"Torznab_(\d+)", s))
)
sec = next((s for _, s in slots if "bj-share" in cfg.get(s, "dispname", fallback="").lower()), None)
if sec is None:
    sec = next((s for n, s in slots if n > 0 and not cfg.get(s, "host", fallback="").strip()), None)
if sec is None:
    used = {n for n, _ in slots} | {0}  # slot 0 is reserved for MAM
    sec = f"Torznab_{next(n for n in range(1, 100) if n not in used)}"
    cfg.add_section(sec)

# Prowlarr exposes BJ-Share site categories as 100000 + site id alongside the
# standard Newznab ones: 10 E-Books, 11 Audiobook, 9 Revistas, 5 Mangás, 12 HQs.
settings = {
    "dispname": "BJ-Share (Prowlarr)",
    "enabled": "True",
    "host": f"http://prowlarr:9696/{idx}/api",
    "api": api_key,
    "generalsearch": "search",
    "booksearch": "book",
    "magsearch": "search",
    "audiosearch": "search",
    "comicsearch": "search",
    "bookcat": "7020,100010",
    "magcat": "7010,100009",
    "audiocat": "3030,100011",
    "comiccat": "7030,100005,100012",
    "extended": "1",
    "dlpriority": "0",
    "dltypes": "A,C,E,M",
    "manual": "False",
    "apilimit": "0",
}
for k, v in settings.items():
    cfg.set(sec, k, v)

with p.open("w") as f:
    cfg.write(f)
print(f"{sec} -> http://prowlarr:9696/{idx}/api (BJ-Share)")
PY

echo "LazyLibrarian restarting with BJ-Share as an extra Torznab provider."
