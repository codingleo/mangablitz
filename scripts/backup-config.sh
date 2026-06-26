#!/usr/bin/env bash
set -euo pipefail

# backup-config.sh
# Backs up the *brains* of the stack — all app configs, databases, API keys, and
# Kavita read-progress — into a timestamped tarball. Does NOT back up data/
# (media is large and replaceable; config is small and precious).
#
# Restore is just: stop stack, extract the tarball over the project root, start.
#
# Usage:
#   ./scripts/backup-config.sh [dest_dir]      (default: ./backups)
#   STAMP=2026-06-25 ./scripts/backup-config.sh /mnt/usb/backups
#
# Tip on the Pi: run from cron, e.g. daily:
#   0 4 * * * cd /srv/mangablitz && ./scripts/backup-config.sh /mnt/usb/backups

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${SCRIPT_DIR}/.."

DEST="${1:-./backups}"
STAMP="${STAMP:-$(date +%Y%m%d-%H%M%S)}"
mkdir -p "${DEST}"
OUT="${DEST}/mangablitz-config-${STAMP}.tar.gz"

# What to back up: per-app configs + Kavita config + env + compose. NOT data/.
PATHS=(
  config
  kavita-config
  .env
  docker-compose.yml
  docker-compose.vpn.yml
)

echo "==> Backing up config to ${OUT}"
EXISTING=()
for p in "${PATHS[@]}"; do [[ -e "$p" ]] && EXISTING+=("$p"); done

# Exclude bulky/regenerable caches inside config dirs.
tar -czf "${OUT}" \
  --exclude='config/*/logs' \
  --exclude='config/suwayomi/cache' \
  --exclude='config/suwayomi/downloads' \
  --exclude='config/*/*.log' \
  "${EXISTING[@]}"

SIZE="$(du -h "${OUT}" | cut -f1)"
echo "==> Done: ${OUT} (${SIZE})"

# Retention: keep the 14 most recent backups in DEST.
KEEP=14
mapfile -t OLD < <(ls -1t "${DEST}"/mangablitz-config-*.tar.gz 2>/dev/null | tail -n +$((KEEP+1)))
if [[ ${#OLD[@]} -gt 0 ]]; then
  echo "==> Pruning $((${#OLD[@]})) old backup(s) (keeping ${KEEP})"
  rm -f "${OLD[@]}"
fi
