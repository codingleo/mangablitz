#!/usr/bin/env bash
set -euo pipefail

# free-port-5000.sh
# Aggressively attempt to free TCP port 5000 on macOS so that
# plain `docker compose up -d` (with "5000:5000" in compose) can succeed.
#
# This is only needed on hosts where Control Center / AirPlay Receiver
# binds 5000 (very common). It is non-sudo and best-effort.

echo "==> Attempting to free port 5000 (killing ControlCenter / AirPlay related processes)"

pkill -9 -f ControlCenter 2>/dev/null || true
pkill -9 -f AirPlay 2>/dev/null || true
pkill -9 -f mediasharingd 2>/dev/null || true
pkill -9 -f AirPlayUIAgent 2>/dev/null || true

sleep 0.4

for i in {1..15}; do
  if lsof -ti:5000 >/dev/null 2>&1; then
    echo "  port still in use, killing again ($i)..."
    pkill -9 -f ControlCenter 2>/dev/null || true
    pkill -9 -f AirPlay 2>/dev/null || true
    sleep 0.25
  else
    echo "  port 5000 appears free."
    break
  fi
done

if lsof -ti:5000 >/dev/null 2>&1; then
  echo "WARNING: port 5000 still appears bound after attempts."
  echo "You may need to disable AirPlay Receiver in System Settings > General > AirDrop & Handoff."
  lsof -i :5000 -P -n | cat || true
  exit 1
fi

echo "==> Port 5000 is free. Ready for docker compose up -d with published 5000."
