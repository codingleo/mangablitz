#!/usr/bin/env bash
set -euo pipefail

# wait-for-http.sh
# Polls a URL until it responds, optionally requiring a body marker string.
# Generalizes wait-for-kavita.sh for the multi-service *arr stack.
#
# Usage:
#   ./scripts/wait-for-http.sh <url> [timeout_seconds] [body_marker]
# Examples:
#   ./scripts/wait-for-http.sh http://localhost:5000 300 kavita
#   ./scripts/wait-for-http.sh http://localhost:9696 120          # any 2xx/3xx
#   ./scripts/wait-for-http.sh http://localhost:8191 60 FlareSolverr
#
# Exit 0 on success, non-zero on timeout.

URL="${1:?usage: wait-for-http.sh <url> [timeout] [body_marker]}"
TIMEOUT="${2:-180}"
MARKER="${3:-}"
INTERVAL=3
START=$(date +%s)

if [[ -n "${MARKER}" ]]; then
  echo "Waiting for ${URL} (timeout ${TIMEOUT}s, expecting '${MARKER}')..."
else
  echo "Waiting for ${URL} (timeout ${TIMEOUT}s)..."
fi

while true; do
  NOW=$(date +%s)
  ELAPSED=$(( NOW - START ))
  if [[ ${ELAPSED} -ge ${TIMEOUT} ]]; then
    echo "ERROR: Timed out after ${ELAPSED}s waiting for ${URL}"
    exit 1
  fi

  # -s silent, --max-time avoids hangs. Accept any reachable response; many
  # *arr apps return 200/302/401 on the root before full init.
  if BODY=$(curl -s --max-time 5 "${URL}" 2>/dev/null); then
    CODE=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "${URL}" 2>/dev/null || echo 000)
    if [[ "${CODE}" =~ ^[23] || "${CODE}" == "401" ]]; then
      if [[ -z "${MARKER}" ]] || echo "${BODY}" | grep -qi "${MARKER}"; then
        echo "SUCCESS: ${URL} responding (HTTP ${CODE}, after ${ELAPSED}s)"
        exit 0
      fi
    fi
  fi

  sleep "${INTERVAL}"
done
