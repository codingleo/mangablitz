# AGENTS.md — operational notes for mangablitz

> This file is the **operational truth** for the live deployment. The [README](README.md)
> covers setup/architecture. **Fresh Pi from SD:** [docs/PI-BOOTSTRAP.md](docs/PI-BOOTSTRAP.md).

## Live deployment reality (as of 2026-08-22)

- **Hardware: Raspberry Pi 5 — 2 GB RAM** (migrated from Pi 3 Model B / 1 GB). USB 3, WiFi
  5 (2.4 + 5 GHz). Use the **official Pi 5 USB-C PSU (5 V / 5 A, 27 W)** — phone chargers
  brown out under load.
- **Pi online** at `mangablitz.local` (`192.168.1.205`, DHCP). Stack at `/srv/mangablitz`;
  `data` → `/mnt/ssd/data`. **Stack:** Kavita, qBittorrent, Prowlarr, LazyLibrarian,
  FlareSolverr, Suwayomi (Kapowarr removed).
- **Tailscale** host-installed — complete browser login then `./scripts/tailscale-serve.sh`.
- **MAM** in Prowlarr via `./scripts/add-mam-indexer.sh` (`mam_id` from MAM Security page).
- **Suwayomi** extension store + FlareSolverr wired in `docker-compose.yml` (see bootstrap doc).
- **Boots from SD card** (Raspberry Pi OS / Debian 13). Content on USB SSD at `/mnt/ssd`.

## Connecting to the Pi

- Host: `mangablitz.local` (mDNS) — currently `192.168.1.205` (DHCP, dynamic; prefer the name).
- **Auth is password-based** (SSH keys are NOT installed). User is `codingleo`.
  **Ask the user for the password** — it is intentionally NOT stored in this repo.
  For non-interactive runs: `sshpass -p '<pw>' ssh codingleo@mangablitz.local '<cmd>'`.
- `sudo` also needs the password: `echo '<pw>' | sudo -S -p '' <cmd>`.
- **Tailscale** is a second way in: live node `mangablitz-1.tail2a24ea.ts.net`; Kavita HTTPS after
  `scripts/tailscale-serve.sh` (uses `KAVITA_PORT` from `.env`, currently **5500** on Pi).
- Force IPv4 (`ssh -4`) — the box advertises a public IPv6 that mis-routes SSH.

## Bootstrap helpers (on the Pi, from `/srv/mangablitz`)

| Script | Purpose |
|--------|---------|
| `./scripts/bootstrap-pi.sh status` | SSD, RAM, containers, HTTP probes |
| `./scripts/bootstrap-pi.sh urls` | LAN URLs |
| `./scripts/add-mam-indexer.sh '<mam_id>'` | MAM → Prowlarr + LazyLibrarian Torznab |
| `./scripts/wire-lazylibrarian-mam.sh` | Re-point LL Torznab to MAM (if stuck on Nyaa id 1) |
| `./scripts/add-bjshare-indexer.sh '<cookie>'` | BJ-Share → Prowlarr (create or refresh cookie) + LL Torznab slot |
| `./scripts/wire-lazylibrarian-bjshare.sh` | Re-add BJ-Share as extra LL Torznab (MAM keeps `Torznab_0`) |
| `./scripts/tailscale-serve.sh` | Kavita on HTTPS after Tailscale login |
| `./scripts/tailscale-serve-jellyfin.sh` | Private Jellyfin HTTPS on Tailscale port 8443 |
| `./scripts/scan-library.sh` | On-disk vs Kavita index counts |
| `KAVITA_PASS=... ./scripts/kavita-scan.sh` | Trigger Kavita scan-all via API |
| `scripts/mode.sh books\|manga\|status` | Memory toggle if full stack is too tight |

Step-by-step from blank SD: **[docs/PI-BOOTSTRAP.md](docs/PI-BOOTSTRAP.md)**.

## Memory → boot profile

On **2 GB**, the full stack should run more comfortably without Kapowarr (~500 MB RAM free
with swap under load — monitor with `scripts/bootstrap-pi.sh status`).

The Pi 3 **toggle** (`mode.sh`) remains the fallback if qBittorrent dies or swap balloons:

- **Always-on:** Kavita + qBittorrent (MAM seeding).
- **Toggle (if needed):** `Suwayomi` XOR `Prowlarr + LazyLibrarian`.
- **Everything:** `docker compose up -d` (all services in compose).

```bash
scripts/mode.sh status     # containers + RAM + seeding torrent count
scripts/mode.sh manga      # Suwayomi up, book-search paused
scripts/mode.sh books      # Prowlarr + LazyLibrarian up, Suwayomi stopped
```

## Suwayomi + Manga Plus (not Prowlarr)

- **Extensions:** v2.x needs an extension **store URL** (in compose as `EXTENSION_STORES`).
  Keiyoushi: `https://raw.githubusercontent.com/keiyoushi/extensions/repo/index.min.json`
- **Which to install:** [docs/SUWAYOMI-EXTENSIONS.md](docs/SUWAYOMI-EXTENSIONS.md) — MangaDex,
  ComicK, Webtoons, manhwa/manhua scan groups.
- **FlareSolverr:** Suwayomi uses `http://flaresolverr:8191` — separate from Prowlarr's
  FlareSolverr proxy setting. Env vars in `docker-compose.yml`.
- **Downloads:** `/data/media/manga` (CBZ) → Kavita manga library.
- **mam_id** for torrent books is unrelated — that is MAM via Prowlarr/LazyLibrarian.

## BJ-Share (pt-BR private tracker)

- Prowlarr Cardigann definition `bjshare`, **cookie** auth (full Cookie header, expires —
  re-run `add-bjshare-indexer.sh` with a fresh one; it updates in place). Torrent grouping
  must be **disabled** in the BJ-Share account settings.
- Categories: Mangás (Prowlarr `100005`), HQs (`100012`), E-Books (`100010`), Audiobook
  (`100011`), Revistas (`100009`). All also map to the standard 7030/7020/3030/7010.
- LazyLibrarian uses it as an **extra** Torznab slot for books, audiobooks and comics.
  **Manga packs** are grabbed by hand (Prowlarr search → qBit category `manga` → save path
  `/data/media/manga`, seeded in place), then scanned in Kavita.
- Same seeding discipline as MAM: **no auto-delete**, watch hit-and-run. Never commit the
  cookie.

## Western comics (LazyLibrarian / MAM, not Kapowarr)

Kapowarr was removed from the stack. For graphic novels and comic packs on MAM, use
**LazyLibrarian Wanted** (Torznab → Prowlarr MAM). Manual drops still work: copy CBZ/CBR
into `data/media/comics` → Kavita **Comic** library at `/comics`.

## Downloads are locked to the SSD

- Chain: container `/data` → `/srv/mangablitz/data` (symlink) → `/mnt/ssd/data`. qBittorrent
  saves to `/data/torrents/books`; incomplete → `/data/torrents/incomplete`.
- **Guard:** `/etc/systemd/system/docker.service.d/ssd-mount.conf` →
  `[Unit] RequiresMountsFor=/mnt/ssd`.

## Kavita does not auto-sync

LazyLibrarian and Suwayomi write to `data/media/*` but **Kavita only indexes on library
scan** (folder watching is unreliable on Docker bind mounts).

After new downloads:

```bash
./scripts/scan-library.sh              # compare disk vs index
KAVITA_PASS='...' ./scripts/kavita-scan.sh   # or scan in UI → Libraries → Scan All
```

Typical paths: manga `/manga`, books `/books`, comics `/comics` (container paths).
**Books** (ebooks/audio): LazyLibrarian + MAM → `/data/media/books` → Kavita **Books** library.
**Comics** (CBR/CBZ): LazyLibrarian MAM or manual copy → `/data/media/comics` → Kavita **Comic**.
Books download to `/data/torrents/books` first, then LazyLibrarian imports to
`/data/media/books` — Kavita reads **media**, not torrents staging.

## ⚠️ Power / USB — watch `vcgencmd get_throttled`

Under-voltage blocks clean boot and WiFi. Official **Pi 5 27 W USB-C** PSU required.

## Troubleshooting playbook: "I can't reach the Pi"

```bash
ping -c3 mangablitz.local
nc -z -G3 mangablitz.local 22
ssh -4 -o ConnectTimeout=8 codingleo@mangablitz.local exit
curl -m8 -o /dev/null -w '%{http_code}\n' http://mangablitz.local:8080/
```

- **Ping fails** → booting, powered off, bad WiFi imager config, or **under-voltage PSU**.
- **Ping OK but all services timeout** → memory thrash or I/O hang; power-cycle, check
  `vcgencmd get_throttled` and `free -h`.
- **`mangablitz.local` won't resolve but the IP works** (pages "never load" by name) →
  Avahi hit a host-name conflict at boot and renamed itself `mangablitz-2.local`
  (`journalctl -u avahi-daemon | grep -i conflict`). Cause: Avahi announcing on Docker
  `veth`/bridge interfaces. Fix (applied 2026-11-05): `allow-interfaces=wlan0,eth0` under
  `[server]` in `/etc/avahi/avahi-daemon.conf`, then `sudo systemctl restart avahi-daemon`.
  Verify from the Mac: `dns-sd -G v4 mangablitz.local`.

Once on the box: `mount | grep /mnt/ssd`, `docker ps -a`, `./scripts/bootstrap-pi.sh status`.

## Key files & backups (on the Pi)

- Compose: `/srv/mangablitz/docker-compose.yml`
- qBittorrent conf: `config/qbittorrent/qBittorrent/qBittorrent.conf` (edit only when stopped)
- **MAM seeding:** default `max_active_torrents=5` queues most torrents (`queuedUP`, ratio 0).
  Run `./scripts/fix-qbit-seeding.sh` after bulk adds — targets 100 active uploads + force-start.
- SSD guard: `/etc/systemd/system/docker.service.d/ssd-mount.conf`
- qBittorrent peer port `56881` (MAM-safe); UPnP via `upnp-refresh.timer`
- **Do not auto-delete MAM torrents** (ratio tracker)
- **MAM search/download rate:** forum rule 3.1 targets forum spam; automated Torznab/API
  hammering still triggers HTTP 400 throttles, unsatisfied limits, and account risk. Bulk scripts
  default **45s** between searches and **`--max=10–15`** per session — wait **hours** between batches.
  Do not run full 164-query audits in one sitting. While download-banned (unsatisfied torrents),
  only seed — no new searches or `.torrent` pulls.

## LG TV movie playback (added 2026-11-08)

- **Jellyfin** runs in the opt-in `movies` profile; start with `make movies-up`,
  stop with `make movies-down`. LG webOS app server: `http://192.168.1.205:8096`
  (confirm DHCP address if it changes). Guide: [docs/JELLYFIN-LG-TV.md](docs/JELLYFIN-LG-TV.md).
- Movies library reads `/movies` (`data/media/movies`) and `/movie-downloads`
  (`data/torrents/movies`) **read-only**. Existing movie torrents stay in place.
  Cache is SSD-backed at `data/cache/jellyfin`; app state is `config/jellyfin`.
- Users: `admin` for management, `TV` for playback. **Video transcoding disabled
  for both**, audio transcoding/remuxing allowed. Previews/chapter extraction off.
  General remote access is disabled; home subnet `192.168.1.0/24` and Tailscale
  ranges `100.64.0.0/10`, `fd7a:115c:a1e0::/48` are explicitly treated as local.
- **Private VPN access:** `https://mangablitz-1.tail2a24ea.ts.net:8443` via host
  Tailscale Serve to `127.0.0.1:8096`. Clients must connect to the same tailnet.
  Existing Kavita HTTPS stays on port 443. Known proxies are `127.0.0.1`, `::1`,
  and the Docker gateway `172.18.0.1`; re-check the gateway after network changes.
  No Funnel or public router port forwarding. See the Jellyfin guide for Android.
- CPU capped at one core. The live Pi has **no memory cgroup controller**, so the
  Compose 768 MB memory limit is **not enforced**. Check `free -h`; after initial
  scan it had about 593 MiB available. Do not enable video transcoding on this box.

## Working conventions

- Containers talk by name on the compose network (`qbittorrent`, `prowlarr`, …), not `localhost`.
- LazyLibrarian → qBit: host `qbittorrent`, port `8080`, user `admin`, WebUI password.
- Edit `qBittorrent.conf` only while qBittorrent is **stopped**.
- Never commit `mam_id`, the BJ-Share cookie, Tailscale keys, or app passwords to git.
