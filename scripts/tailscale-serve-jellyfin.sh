#!/usr/bin/env bash
# Run on the Pi. Add private Jellyfin HTTPS without changing Kavita on port 443.
set -euo pipefail
cd "$(dirname "$0")/.."

command -v tailscale >/dev/null || { echo 'Install Tailscale first.' >&2; exit 1; }
tailscale status --json | python3 -c 'import json,sys; s=json.load(sys.stdin); sys.exit(0 if s.get("BackendState")=="Running" else "Connect Tailscale first: sudo tailscale up")'

# shellcheck disable=SC1091
[[ ! -f .env ]] || source .env
port="${JELLYFIN_PORT:-8096}"
curl -fsS --max-time 5 "http://127.0.0.1:${port}/health" >/dev/null

# This is Tailscale Serve (private to the tailnet). It persists across reboots.
sudo tailscale serve --bg --https=8443 "http://127.0.0.1:${port}"
tailscale serve status
echo 'Jellyfin must also treat 100.64.0.0/10 and fd7a:115c:a1e0::/48 as local networks.'
echo 'See docs/JELLYFIN-LG-TV.md for remote device setup.'
