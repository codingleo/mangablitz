#!/usr/bin/env bash
# bootstrap-pi.sh — post-deploy checks on the Raspberry Pi (run from /srv/mangablitz).
#
# Usage:
#   ./scripts/bootstrap-pi.sh status
#   ./scripts/bootstrap-pi.sh urls
#
# Full step-by-step: docs/PI-BOOTSTRAP.md
set -euo pipefail
cd "$(dirname "$0")/.."

status() {
  echo "=== mangablitz Pi bootstrap status ==="
  echo ""
  echo "--- SSD ---"
  if mountpoint -q /mnt/ssd 2>/dev/null; then
    echo "  /mnt/ssd mounted: $(df -h /mnt/ssd | awk 'NR==2{print $2" total, "$3" used, "$4" avail"}')"
  else
    echo "  WARN: /mnt/ssd not mounted"
  fi
  if [[ -L data ]] && [[ "$(readlink -f data)" == *"/mnt/ssd/data"* ]]; then
    echo "  data symlink: OK -> $(readlink -f data)"
  else
    echo "  WARN: data should symlink to /mnt/ssd/data (ln -sfn /mnt/ssd/data data)"
  fi
  echo ""
  echo "--- Power ---"
  if command -v vcgencmd >/dev/null; then
    echo "  throttled: $(vcgencmd get_throttled) (0x0 = OK)"
  fi
  echo ""
  echo "--- Memory ---"
  free -h | awk '/Mem:|Swap:/'
  echo ""
  echo "--- Docker ---"
  if command -v docker >/dev/null; then
    docker compose ps --format 'table {{.Name}}\t{{.Status}}' 2>/dev/null || docker compose ps
  else
    echo "  docker not installed"
  fi
  echo ""
  echo "--- HTTP (localhost) ---"
  # shellcheck disable=SC1091
  [[ -f .env ]] && source .env
  kport="${KAVITA_PORT:-5000}"
  for spec in "${kport}:Kavita" "8080:qBittorrent" "9696:Prowlarr" "5299:LazyLibrarian" \
              "4567:Suwayomi" "5656:Kapowarr" "8191:FlareSolverr"; do
    port="${spec%%:*}"
    name="${spec#*:}"
    code=$(curl -s -o /dev/null -m5 -w '%{http_code}' "http://127.0.0.1:${port}/" 2>/dev/null || echo "000")
    echo "  ${name} (:${port}): ${code}"
  done
  echo ""
  echo "--- Tailscale ---"
  if command -v tailscale >/dev/null; then
    tailscale status 2>&1 | head -3
  else
    echo "  not installed (see docs/PI-BOOTSTRAP.md §5 Tailscale)"
  fi
  echo ""
  echo "--- Next steps if fresh ---"
  echo "  MAM:     ./scripts/add-mam-indexer.sh '<mam_id>'  (MAM Preferences → Security)"
  echo "  LL→MAM:  ./scripts/wire-lazylibrarian-mam.sh if wanted books don't hit qBit"
  echo "  Kapowarr: ./scripts/bootstrap-kapowarr.sh — docs/KAPOWARR.md (GetComics, not Prowlarr)"
  echo "  Suwayomi: docs/SUWAYOMI-EXTENSIONS.md — install MangaDex + MANGA Plus, etc."
  echo "  Kavita:  ./scripts/scan-library.sh then KAVITA_PASS=... ./scripts/kavita-scan.sh"
  echo "  Guide:   docs/PI-BOOTSTRAP.md"
}

urls() {
  # shellcheck disable=SC1091
  [[ -f .env ]] && source .env
  host="${MANGABLITZ_HOST:-mangablitz.local}"
  kport="${KAVITA_PORT:-5000}"
  cat <<EOF
Kavita           http://${host}:${kport}
qBittorrent      http://${host}:8080
Prowlarr         http://${host}:9696
LazyLibrarian    http://${host}:5299
Suwayomi         http://${host}:4567
Kapowarr         http://${host}:5656
FlareSolverr     http://${host}:8191
EOF
}

case "${1:-status}" in
  status|"") status ;;
  urls) urls ;;
  *)
    echo "Usage: $0 [status|urls]"
    exit 1
    ;;
esac
