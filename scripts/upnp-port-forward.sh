#!/bin/sh
# Keep a UPnP port mapping alive for qBittorrent's peer port so the box stays
# "Connectable" on trackers (notably MyAnonaMouse) WITHOUT touching the router.
#
# Why this exists: the home router (TIM Wizard) locks its admin panel — no
# port-forward UI — but it has UPnP IGD enabled and the connection is NOT behind
# CGNAT (router WAN IP == public IP), so the Pi can open the port itself.
#
# Run on the Pi HOST (not in Docker — the container's bridge network can't reach
# the router's UPnP via SSDP). Installed as /usr/local/bin/upnp-port-forward.sh
# and fired by upnp-refresh.timer every ~20min + on boot, so the mapping survives
# router reboots and the Pi's dynamic DHCP IP (it re-detects the current LAN IP).
#
# PORT must match TORRENTING_PORT in .env (and qBittorrent's listen port).
# Verify from outside with:  curl -4 https://ifconfig.co/port/56881   (reachable:true)
PORT=56881
IP=$(ip route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src") print $(i+1); exit}')
[ -z "$IP" ] && IP=$(hostname -I | awk '{print $1}')
[ -z "$IP" ] && exit 1
# Self-heal on DHCP IP change: the router gives this mapping a multi-day lease, so
# a stale entry pointing at the Pi's OLD IP survives a lease change and makes a
# plain -a (AddPortMapping) fail with 718 ConflictInMappingEntry — leaving us
# un-connectable until someone notices. Delete any existing mapping on PORT first,
# then re-add for the CURRENT IP. -d is a no-op (returns nonzero) when none exists.
/usr/bin/upnpc -d "$PORT" TCP >/dev/null 2>&1
/usr/bin/upnpc -d "$PORT" UDP >/dev/null 2>&1
# UDP often fails with code 718 (ConflictInMappingEntry) on this router — it maps
# the external port single-protocol. Harmless: MAM's connectability check is TCP.
/usr/bin/upnpc -e qbittorrent-mam -a "$IP" "$PORT" "$PORT" TCP 0 >/dev/null 2>&1
/usr/bin/upnpc -e qbittorrent-mam -a "$IP" "$PORT" "$PORT" UDP 0 >/dev/null 2>&1
exit 0
