# CLAUDE.md — operational notes for mangablitz

> This file is the **operational truth** for the live deployment. The [README](README.md)
> covers setup/architecture and still describes the *aspirational* Pi 5; reality differs —
> read this first. Deep history lives in the user's Claude memory (`pi-provisioning.md`).

## Live deployment reality (as of 2026-06-29)

- **Hardware: Raspberry Pi 3 Model B — 1 GB RAM, 4 cores, USB 2.0** (NOT the Pi 5 the
  README targets; Pi 5 is still the eventual goal). The 1 GB ceiling drives almost every
  operational decision below.
- **Boots from SD card** (Raspberry Pi OS / Debian 13). Content lives on an **external USB
  SSD** mounted at `/mnt/ssd` (~938 GB, ext4, by UUID in `/etc/fstab` with `nofail`).
- **Deployed stack path on the Pi: `/srv/mangablitz`** (this repo is the *source*; the Pi
  has its own copy + live `config/`). `data` there is a symlink → `/mnt/ssd/data`.

## Connecting to the Pi

- Host: `mangablitz.local` (mDNS) — currently `192.168.1.63` (DHCP, dynamic; prefer the name).
- **Auth is password-based** (SSH keys are NOT installed). User is `codingleo`.
  **Ask the user for the password** — it is intentionally NOT stored in this repo.
  For non-interactive runs: `sshpass -p '<pw>' ssh codingleo@mangablitz.local '<cmd>'`.
- `sudo` also needs the password: `echo '<pw>' | sudo -S -p '' <cmd>`.
- **Tailscale** is a second way in: node `mangablitz.tail2a24ea.ts.net`; Kavita is served at
  `https://mangablitz.tail2a24ea.ts.net`.
- Force IPv4 (`ssh -4`) — the box advertises a public IPv6 that mis-routes SSH.

## The 1 GB constraint → boot profile

All services can't run at once on 1 GB. Auto-starting everything just makes boot a memory
race where random survivors win (it once left **qBittorrent — the MAM seeder — dead**).
Settled strategy:

- **Always-on:** Kavita + qBittorrent.
- **Toggle (pick ONE):** `Suwayomi` (manga) **XOR** `Prowlarr + LazyLibrarian` (books).
- **Boot default = BOOKS.** Kavita + qBittorrent + Prowlarr + LazyLibrarian are
  `restart: unless-stopped` (auto-start). **Suwayomi is `restart: no`** (in the live
  container AND `docker-compose.yml`) so it never steals RAM at boot.
- Healthy Books footprint: ~270 MB available / ~300 MB swap.

**Toggle helper: `scripts/mode.sh`** (run on the Pi, from `/srv/mangablitz`):
```bash
scripts/mode.sh status     # containers + RAM + how many torrents still seeding
scripts/mode.sh manga      # Suwayomi up, book-search paused (seeding continues)
scripts/mode.sh books      # Prowlarr + LazyLibrarian up, manga paused (default)
```
Always-on (Kavita + qBittorrent) is never touched, so seeding/MAM ratio is safe across
toggles. Next reboot returns to Books by design. Do NOT run Suwayomi + Prowlarr/LazyLibrarian
together.

## Downloads are locked to the SSD

- Chain: container `/data` → `/srv/mangablitz/data` (symlink) → `/mnt/ssd/data`. qBittorrent
  saves to `/data/torrents/books`; incomplete → `/data/torrents/incomplete`. All on the SSD.
- Stale linuxserver `/downloads` paths were removed from `qBittorrent.conf` (they were
  unmapped → would hit the SD card if the "incomplete folder" UI toggle ever flipped).
- **Guard:** `/etc/systemd/system/docker.service.d/ssd-mount.conf` →
  `[Unit] RequiresMountsFor=/mnt/ssd`. If the SSD isn't mounted, **Docker won't start at
  all** — downloads can never silently fall onto the SD card. Tradeoff: stack stays down
  until the SSD is back (acceptable; the safe failure mode).

## ⚠️ Open hardware issue — the real root cause

`vcgencmd get_throttled` returns **`0x50005`** = under-voltage present + occurred, throttled
+ occurred. The bus-powered SSD browns out and **drops off USB**; because the Pi 3 shares
USB + Ethernet on one chip, that also resets the network. This causes the recurring "box is
up but nothing responds" hang (kernel answers pings; all userland blocks on I/O wait).

**Software hardening (boot profile, SSD guard) makes the box *survive* this — it does NOT
fix it.** The real fix is physical and on the user:
- Official **5.1 V / 2.5 A** Pi 3 PSU (not a phone charger).
- **Powered USB hub** for the SSD (stop bus-powering it) + a thick, short cable.
- Long term: migrate to the **Pi 5 (4–8 GB)** for the full stack.

## Troubleshooting playbook: "I can't reach the Pi"

Diagnose by layer — the break point tells you the cause. Run from the user's Mac:
```bash
ping -c3 192.168.1.63                       # kernel/network alive?
nc -z -G3 192.168.1.63 22                   # TCP accepted? (port open)
ssh -4 -o ConnectTimeout=8 codingleo@mangablitz.local exit   # does sshd respond?
curl -m8 -o /dev/null -w '%{http_code}\n' http://192.168.1.63:8080/   # app responds?
```
- **Ping OK + TCP accepts + NO app/ssh response (banner timeout, HTTP 000) across *every*
  service** → the box is hung at userland (under-voltage I/O stall or memory thrash), NOT
  an SSH problem. Recovery: power-cycle. Then capture evidence (see below).
- **Ping fails entirely** → still booting (Pi 3 takes 30–60 s) or powered off.

Once back in, confirm the cause:
```bash
vcgencmd get_throttled          # 0x50005 = under-voltage (the usual culprit)
free -h                         # swap heavily used = memory pressure
mount | grep /mnt/ssd           # SSD actually mounted?
docker ps -a                    # which containers died (Exited 255 = lost the RAM race)
```
> **journald is volatile here** — `journalctl -b -1` (previous/crashed boot) is EMPTY, so the
> crash moment is unrecoverable.

**Make the next crash diagnosable — enable persistent journald** (do this once, on the Pi):
```bash
sudo mkdir -p /var/log/journal
sudo systemd-tmpfiles --create --prefix /var/log/journal
sudo systemctl restart systemd-journald
journalctl --list-boots          # should now show more than just boot 0
```
After this, a hang followed by a power-cycle leaves `journalctl -b -1` populated, so you can
see whether the prior boot died of under-voltage/USB-drop vs memory thrash. Cost: a small
amount of extra SD writes (acceptable; logs are capped by `SystemMaxUse`, default ~10% of the
fs). Optionally cap it: `sudo mkdir -p /etc/systemd/journald.conf.d && printf '[Journal]\nSystemMaxUse=200M\n' | sudo tee /etc/systemd/journald.conf.d/cap.conf && sudo systemctl restart systemd-journald`.

## Key files & backups (on the Pi)

- Compose: `/srv/mangablitz/docker-compose.yml` (backup: `.bak.profile`)
- qBittorrent conf: `/srv/mangablitz/config/qbittorrent/qBittorrent/qBittorrent.conf`
  (backup: `.bak.predl`)
- SSD guard: `/etc/systemd/system/docker.service.d/ssd-mount.conf`
- qBittorrent peer port is `56881` (MAM blacklists 6881–6999); port-forwarded via UPnP
  (`upnp-refresh.timer`). MAM is ratio-based — **do not auto-delete its torrents.**

## Working conventions

- Containers talk by name on the compose network (`qbittorrent`, `prowlarr`, …), not `localhost`.
- Edit `qBittorrent.conf` only while qBittorrent is **stopped**.
- Always back up a config before editing it on the Pi.
- Don't claim a fix works without re-running the verification commands above.
