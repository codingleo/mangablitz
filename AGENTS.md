# AGENTS.md — operational notes for mangablitz

> This file is the **operational truth** for the live deployment. The [README](README.md)
> covers setup/architecture. **Fresh Pi from SD:** [docs/PI-BOOTSTRAP.md](docs/PI-BOOTSTRAP.md).

## Live deployment reality (as of 2026-08-22)

- **Hardware: Raspberry Pi 5 — 2 GB RAM** (migrated from Pi 3 Model B / 1 GB). USB 3, WiFi
  5 (2.4 + 5 GHz). Use the **official Pi 5 USB-C PSU (5 V / 5 A, 27 W)** — phone chargers
  brown out under load.
- **Pi online** at `mangablitz.local` (`192.168.1.205`, DHCP). Stack at `/srv/mangablitz`;
  `data` → `/mnt/ssd/data`. **Full stack running** (books + manga + comics): Kavita,
  qBittorrent, Prowlarr, LazyLibrarian, FlareSolverr, Suwayomi, Kapowarr (~1.5 GB RAM +
  swap under load — monitor with `scripts/bootstrap-pi.sh status`).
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
- **Tailscale** is a second way in: node `mangablitz.tail2a24ea.ts.net`; Kavita HTTPS after
  `scripts/tailscale-serve.sh` (uses `KAVITA_PORT` from `.env`, currently **5500** on Pi).
- Force IPv4 (`ssh -4`) — the box advertises a public IPv6 that mis-routes SSH.

## Bootstrap helpers (on the Pi, from `/srv/mangablitz`)

| Script | Purpose |
|--------|---------|
| `./scripts/bootstrap-pi.sh status` | SSD, RAM, containers, HTTP probes |
| `./scripts/bootstrap-pi.sh urls` | LAN URLs |
| `./scripts/add-mam-indexer.sh '<mam_id>'` | MAM → Prowlarr + LazyLibrarian Torznab |
| `./scripts/wire-lazylibrarian-mam.sh` | Re-point LL Torznab to MAM (if stuck on Nyaa id 1) |
| `./scripts/bootstrap-kapowarr.sh` | Kapowarr FlareSolverr + concurrent DDL defaults |
| `./scripts/tailscale-serve.sh` | Kavita on HTTPS after Tailscale login |
| `./scripts/scan-library.sh` | On-disk vs Kavita index counts |
| `KAVITA_PASS=... ./scripts/kavita-scan.sh` | Trigger Kavita scan-all via API |
| `scripts/mode.sh books\|manga\|status` | Memory toggle if full stack is too tight |

Step-by-step from blank SD: **[docs/PI-BOOTSTRAP.md](docs/PI-BOOTSTRAP.md)**.

## Memory → boot profile

On **2 GB**, the **full stack is running** in practice (~500 MB RAM free, swap used).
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

## Kapowarr + Western comics (not Prowlarr)

- **Source:** GetComics / DDL (Mega, Pixeldrain, …) — **no** Prowlarr/Torznab/MAM indexers.
  See [docs/KAPOWARR.md](docs/KAPOWARR.md).
- **FlareSolverr:** `http://flaresolverr:8191` in Kapowarr Settings (separate from Prowlarr/Suwayomi).
- **Paths:** root `/data/media/comics`, staging `/data/torrents/comics` → Kavita **Comic** `/comics`.
- **Defaults:** `./scripts/bootstrap-kapowarr.sh` (FlareSolverr URL, concurrent DDL=3).
- **Blocklist:** failed GetComics URLs are blocked — clear in Kapowarr Settings → Blocklist to retry.
- **qBittorrent:** only for GetComics torrent links; MAM book torrents use LazyLibrarian.

## Downloads are locked to the SSD

- Chain: container `/data` → `/srv/mangablitz/data` (symlink) → `/mnt/ssd/data`. qBittorrent
  saves to `/data/torrents/books`; incomplete → `/data/torrents/incomplete`.
- **Guard:** `/etc/systemd/system/docker.service.d/ssd-mount.conf` →
  `[Unit] RequiresMountsFor=/mnt/ssd`.

## Kavita does not auto-sync

LazyLibrarian, Suwayomi, and Kapowarr write to `data/media/*` but **Kavita only
indexes on library scan** (folder watching is unreliable on Docker bind mounts).

After new downloads:

```bash
./scripts/scan-library.sh              # compare disk vs index
KAVITA_PASS='...' ./scripts/kavita-scan.sh   # or scan in UI → Libraries → Scan All
```

Typical paths: manga `/manga`, books `/books`, comics `/comics` (container paths).
**Comics** (Marvel/DC): Kapowarr → `/data/media/comics` → Kavita **Comic** library.
**Books** (ebooks/audio): LazyLibrarian + MAM → `/data/media/books` → Kavita **Books** library.
Marking graphic novels **Wanted** in LazyLibrarian can work via MAM (CBR/CBZ), but series
monitoring belongs in **Kapowarr**, not LazyLibrarian.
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

Once on the box: `mount | grep /mnt/ssd`, `docker ps -a`, `./scripts/bootstrap-pi.sh status`.

## Key files & backups (on the Pi)

- Compose: `/srv/mangablitz/docker-compose.yml`
- qBittorrent conf: `config/qbittorrent/qBittorrent/qBittorrent.conf` (edit only when stopped)
- SSD guard: `/etc/systemd/system/docker.service.d/ssd-mount.conf`
- qBittorrent peer port `56881` (MAM-safe); UPnP via `upnp-refresh.timer`
- **Do not auto-delete MAM torrents** (ratio tracker)

## Working conventions

- Containers talk by name on the compose network (`qbittorrent`, `prowlarr`, …), not `localhost`.
- LazyLibrarian → qBit: host `qbittorrent`, port `8080`, user `admin`, WebUI password.
- Edit `qBittorrent.conf` only while qBittorrent is **stopped**.
- Never commit `mam_id`, Tailscale keys, or app passwords to git.
