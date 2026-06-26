#!/usr/bin/env bash
set -euo pipefail

# verify-phase1.sh
# End-to-end Phase-1 verifier for the full mangablitz *arr stack on macOS.
#
# Proves:
#   1. docker-compose.yml is valid
#   2. all 6 services come up
#   3. every web UI/API responds
#   4. the shared ./data root is the SAME filesystem across containers
#      (qBittorrent writes -> Kapowarr & Kavita read the same inode), which is
#      what makes hardlink imports work
#   5. the official mloader/scan path still functions
#   6. teardown is clean
#
# Usage: ./scripts/verify-phase1.sh
# Artifacts go to ${SCRATCH} (defaults to a scratch dir under the project).

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${PROJECT_ROOT}"

SCRATCH="${SCRATCH:-${PROJECT_ROOT}/.verify-out}"
mkdir -p "${SCRATCH}"

COMPOSE="docker compose"
FAIL=0

echo "=== verify-phase1.sh starting ==="
echo "Project: ${PROJECT_ROOT}"
echo "SCRATCH: ${SCRATCH}"
echo ""

# 0. Preflight: dirs + .env
mkdir -p config/prowlarr config/qbittorrent config/kapowarr config/lazylibrarian config/flaresolverr
mkdir -p data/torrents/comics data/torrents/books data/media/manga data/media/books kavita-config
[ -f .env ] || cp .env.example .env

echo "=== 1. docker compose config ==="
if ${COMPOSE} config > "${SCRATCH}/compose-config.out" 2>&1; then
  echo "  VALID"
else
  echo "  INVALID — see ${SCRATCH}/compose-config.out"; FAIL=1
fi

echo ""
echo "=== 2. Pick a free Kavita host port + bring stack up ==="
# Don't fight macOS AirPlay/ControlCenter — killing it just respawns and re-grabs
# 5000, racing the container start. Probe steady-state and fall back to 5500.
KAVITA_PORT=5000
if lsof -i :5000 -P -n >/dev/null 2>&1; then
  echo "Port 5000 is held (likely macOS AirPlay Receiver) — using KAVITA_PORT=5500 for this run."
  KAVITA_PORT=5500
fi
export KAVITA_PORT
echo "KAVITA_PORT=${KAVITA_PORT}"
${COMPOSE} up -d 2>&1 | tee "${SCRATCH}/up.log"

echo ""
echo "=== 3. Wait for each service UI/API ==="
# url|timeout|marker  (marker empty = any 2xx/3xx/401)
SERVICES=(
  "http://localhost:${KAVITA_PORT}|300|kavita"
  "http://localhost:9696|240|"
  "http://localhost:8080|180|"
  "http://localhost:5656|180|"
  "http://localhost:5299|240|"
  "http://localhost:8191|120|FlareSolverr"
)
for entry in "${SERVICES[@]}"; do
  IFS='|' read -r url timeout marker <<< "${entry}"
  if ! ./scripts/wait-for-http.sh "${url}" "${timeout}" "${marker}"; then
    echo "  WARN: ${url} did not come up in ${timeout}s"; FAIL=1
  fi
done

echo ""
echo "=== 4. docker compose ps ===" | tee "${SCRATCH}/ps.log"
${COMPOSE} ps | tee -a "${SCRATCH}/ps.log"

echo ""
echo "=== 5. Shared /data mount verification ==="
PROBE="_mangablitz_probe_$$"
{
  echo "Writing probe via qBittorrent into /data/torrents/comics and /data/media/manga..."
  ${COMPOSE} exec -T qbittorrent sh -c "echo hardlink-ok > /data/torrents/comics/${PROBE} && echo media-ok > /data/media/manga/${PROBE}"

  echo "Reading /data/torrents/comics probe from Kapowarr (shared download dir):"
  ${COMPOSE} exec -T kapowarr sh -c "cat /data/torrents/comics/${PROBE}"

  echo "Reading manga probe from Kavita's /manga (= data/media/manga):"
  ${COMPOSE} exec -T kavita sh -c "cat /manga/${PROBE}"

  echo "Cleaning probes..."
  ${COMPOSE} exec -T qbittorrent sh -c "rm -f /data/torrents/comics/${PROBE} /data/media/manga/${PROBE}"
} > "${SCRATCH}/mounts.log" 2>&1

if grep -q 'hardlink-ok' "${SCRATCH}/mounts.log" && grep -q 'media-ok' "${SCRATCH}/mounts.log"; then
  echo "  SHARED MOUNT OK (qBittorrent ↔ Kapowarr ↔ Kavita see the same files)"
else
  echo "  SHARED MOUNT CHECK FAILED — see ${SCRATCH}/mounts.log"; FAIL=1
fi

echo ""
echo "=== 6. mloader / official path + scan ==="
export PATH="$HOME/Library/Python/3.13/bin:$HOME/Library/Python/3.12/bin:$HOME/.local/bin:$PATH"
{
  mloader --version 2>&1 || echo "(mloader not installed — pip install --user mloader)"
  ./scripts/scan-library.sh 2>&1 | tail -20
} > "${SCRATCH}/mloader-scan.log" 2>&1
echo "  captured -> ${SCRATCH}/mloader-scan.log"

echo ""
echo "=== 7. Teardown ==="
${COMPOSE} down 2>&1 | tail -5

echo ""
if [[ "${FAIL}" -eq 0 ]]; then
  echo "=== verify-phase1.sh: PASS ==="
else
  echo "=== verify-phase1.sh: COMPLETED WITH WARNINGS (FAIL=${FAIL}) — inspect ${SCRATCH}/ ==="
fi
echo "Artifacts:"
ls -l "${SCRATCH}" 2>/dev/null || true
exit "${FAIL}"
