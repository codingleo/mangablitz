#!/usr/bin/env bash
set -euo pipefail

# scan-library.sh
# Proves that storage/ volumes are correctly mounted into the Kavita container.
# Also prints instructions for triggering a real library scan in the UI.
#
# Safe to run whether Kavita is up or not (will show error if down).

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COMPOSE="docker compose"

echo "==> mangablitz library mount verification"
echo "Project root: ${PROJECT_ROOT}"
echo ""

if ! ${COMPOSE} ps --services 2>/dev/null | grep -q kavita; then
  echo "Kavita container not running. Start with: docker compose up -d"
  echo ""
  echo "Host-side contents (for reference):"
  echo "=== data/media/manga ==="
  find "${PROJECT_ROOT}/data/media/manga" -type f 2>/dev/null | head -20 || echo "(empty or missing)"
  echo "=== data/media/books ==="
  find "${PROJECT_ROOT}/data/media/books" -type f 2>/dev/null | head -20 || echo "(empty or missing)"
  exit 0
fi

echo "=== Inside container: /manga (manga storage) ==="
${COMPOSE} exec -T kavita sh -c 'find /manga -type f 2>/dev/null | sort | head -30' || echo "(no files or container not ready)"

echo ""
echo "=== Inside container: /books (books storage) ==="
${COMPOSE} exec -T kavita sh -c 'find /books -type f 2>/dev/null | sort | head -30' || echo "(no files or container not ready)"

echo ""
echo "=== Kavita config dir (host -> container) ==="
ls -la "${PROJECT_ROOT}/kavita-config" 2>/dev/null | head -10 || echo "kavita-config empty"

echo ""
echo "To trigger a full library scan inside Kavita:"
echo "  1. Open http://localhost:5000"
echo "  2. Log in as admin"
echo "  3. Go to each Library → click the 'Scan Library' or refresh button"
echo "  4. Or restart the container to force re-index on startup: docker compose restart kavita"
echo ""
echo "Mount verification complete."
