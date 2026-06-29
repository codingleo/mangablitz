#!/usr/bin/env bash
# mode.sh — flip the mangablitz stack between modes on the 1 GB Pi.
#
# Always on:  kavita (reading) + qbittorrent (seeding — protects MAM ratio)
# Toggle:     manga (Suwayomi)  XOR  books (Prowlarr + LazyLibrarian)
#             (1 GB can't run both alongside Suwayomi)
#
# Usage:  mode.sh [manga|books|status]
set -uo pipefail
export LC_ALL=C
cd "$(cd "$(dirname "$0")" && pwd)/.." || { echo "can't find project dir"; exit 1; }
C="docker compose"
ALWAYS="kavita qbittorrent"

show() {
  echo ""
  echo "=== Containers ==="
  $C ps --format "table {{.Name}}\t{{.Status}}" 2>/dev/null
  echo "=== Memory ==="
  free -h | awk '/Mem:/{print "  RAM: used "$3", avail "$7} /Swap:/{print "  Swap: "$3}'
  n=$(curl -s -m5 http://localhost:8080/api/v2/torrents/info 2>/dev/null \
        | python3 -c "import sys,json;print(len(json.load(sys.stdin)))" 2>/dev/null || echo "?")
  echo "  qBittorrent torrents loaded (still seeding): $n"
}

case "${1:-status}" in
  manga)
    echo ">> MANGA mode: Suwayomi up, book-search paused (seeding continues)"
    $C stop prowlarr lazylibrarian
    $C up -d $ALWAYS suwayomi
    echo "   (Suwayomi takes ~1-2 min to be ready on this hardware)"
    show
    ;;
  books)
    echo ">> BOOKS mode: Prowlarr + LazyLibrarian up, manga paused (seeding continues)"
    $C stop suwayomi
    $C up -d $ALWAYS prowlarr lazylibrarian
    show
    ;;
  status|"")
    show
    ;;
  *)
    echo "Usage: $(basename "$0") [manga|books|status]"
    exit 1
    ;;
esac
