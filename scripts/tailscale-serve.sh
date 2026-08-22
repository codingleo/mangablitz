#!/usr/bin/env bash
# tailscale-serve.sh — publish Kavita over HTTPS on the tailnet (run on the Pi after tailscale up).
#
# Prereq: host Tailscale logged in (`tailscale status` shows your node, not "Logged out").
# Kavita host port comes from KAVITA_PORT in .env (default 5000; Pi may use 5500).
set -euo pipefail
cd "$(dirname "$0")/.."

if ! command -v tailscale >/dev/null; then
  echo "tailscale not installed. See MIGRATION.md §4."
  exit 1
fi

if tailscale status 2>&1 | grep -q 'Logged out'; then
  echo "Tailscale is logged out. Run: sudo tailscale up"
  tailscale status 2>&1 | grep -i 'login.tailscale.com' || true
  exit 1
fi

# shellcheck disable=SC1091
[[ -f .env ]] && source .env
PORT="${KAVITA_PORT:-5000}"

echo "Serving Kavita: https://<pi>.<tailnet>.ts.net -> http://127.0.0.1:${PORT}"
sudo tailscale serve --bg --https=443 "http://127.0.0.1:${PORT}"
tailscale serve status
