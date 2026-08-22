#!/usr/bin/env bash
# bootstrap-kapowarr.sh — apply mangablitz defaults to Kapowarr (DB config).
#
# Kapowarr searches GetComics only (no Prowlarr). This script sets FlareSolverr,
# concurrent DDL, and download paths. qBittorrent must still be added in the UI
# (Settings → Download Clients) if missing.
#
# Usage (on the Pi, stack up):
#   ./scripts/bootstrap-kapowarr.sh
#   ./scripts/bootstrap-kapowarr.sh --check   # report only, no writes
set -euo pipefail
cd "$(dirname "$0")/.."

DB="config/kapowarr/Kapowarr.db"
CHECK_ONLY=false

for arg in "$@"; do
  case "$arg" in
    --check) CHECK_ONLY=true ;;
    -h|--help)
      echo "Usage: $0 [--check]"
      exit 0
      ;;
  esac
done

if [[ ! -f "$DB" ]]; then
  echo "ERROR: $DB not found — open Kapowarr UI once to create config."
  exit 1
fi

python3 - "$DB" "$CHECK_ONLY" <<'PY'
import sqlite3, sys

db_path, check_only = sys.argv[1], sys.argv[2] == "True"
c = sqlite3.connect(db_path)

def get(key):
    row = c.execute("SELECT value FROM config WHERE key=?", (key,)).fetchone()
    return row[0] if row else None

def set_key(key, value):
    if c.execute("SELECT 1 FROM config WHERE key=?", (key,)).fetchone():
        c.execute("UPDATE config SET value=? WHERE key=?", (value, key))
    else:
        c.execute("INSERT INTO config (key, value) VALUES (?, ?)", (key, value))

desired = {
    "flaresolverr_base_url": "http://flaresolverr:8191",
    "concurrent_direct_downloads": 3,
    "download_folder": "/data/torrents/comics/",
    "seeding_handling": "copy",
    # Default proxy_port=8080 breaks FlareSolverr health checks (routes to :8080).
    "proxy_type": None,
    "proxy_host": "",
    "proxy_port": None,
}

print("=== Kapowarr config ===")
for k, want in desired.items():
    cur = get(k)
    mark = "OK" if str(cur) == str(want) else f"want {want!r} (now {cur!r})"
    print(f"  {k}: {mark}")

clients = list(c.execute("SELECT id, client_type, title, base_url FROM external_download_clients"))
print(f"\n=== Download clients ({len(clients)}) ===")
for row in clients:
    print(f"  {row}")
if not clients:
    print("  WARN: no torrent client — add qBittorrent in Settings → Download Clients")
    print("        host qbittorrent, port 8080, user admin")

block = c.execute("SELECT COUNT(*) FROM blocklist").fetchone()[0]
print(f"\n=== Blocklist: {block} entries ===")
if block:
    print("  Failed URLs are blocked from retry — Settings → Blocklist to clear")

cv = get("comicvine_api_key")
print(f"\n=== ComicVine API key: {'set' if cv and len(str(cv)) > 10 else 'MISSING'} ===")

if check_only:
    c.close()
    sys.exit(0)

for k, v in desired.items():
    set_key(k, v)
c.commit()
c.close()
print("\nApplied defaults (FlareSolverr, concurrent DDL=3, download_folder).")
print("Restart Kapowarr if it was already running: docker compose restart kapowarr")
PY

if [[ "$CHECK_ONLY" == false ]]; then
  docker compose restart kapowarr >/dev/null 2>&1 || true
fi
