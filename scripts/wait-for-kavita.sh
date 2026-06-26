#!/usr/bin/env bash
set -euo pipefail

# wait-for-kavita.sh
# Polls until Kavita is responding on http://localhost:5000 with a successful
# response whose body contains "Kavita" (or login/setup text).
# Designed for the literal plain-5000 verification path.
#
# Usage:
#   ./scripts/wait-for-kavita.sh [timeout_seconds]
#
# Exit 0 on success, non-zero on timeout.

TIMEOUT="${1:-300}"   # default 5 minutes
URL="http://localhost:5000"
INTERVAL=3
START=$(date +%s)

echo "Waiting for Kavita on ${URL} (timeout ${TIMEOUT}s)..."

while true; do
  NOW=$(date +%s)
  ELAPSED=$(( NOW - START ))
  if [[ ${ELAPSED} -ge ${TIMEOUT} ]]; then
    echo "ERROR: Timed out after ${ELAPSED}s waiting for Kavita on ${URL}"
    exit 1
  fi

  # Use -f to fail on HTTP errors, -s silent, --max-time to avoid hanging
  if BODY=$(curl -sf --max-time 5 "${URL}" 2>/dev/null | cat); then
    if echo "${BODY}" | grep -qi 'kavita'; then
      echo "SUCCESS: Kavita responding on ${URL} (after ${ELAPSED}s)"
      exit 0
    fi
  fi

  sleep "${INTERVAL}"
done
