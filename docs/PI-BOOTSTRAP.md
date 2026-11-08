# Pi 5 bootstrap — from blank SD to full stack

Operational cheat sheet distilled from the 2026-08-22 Pi 3 → Pi 5 migration.
For day-to-day ops see [AGENTS.md](../AGENTS.md). For lift-and-shift see [MIGRATION.md](../MIGRATION.md).

## Lessons learned (short)

| Topic | Lesson |
|-------|--------|
| **Power** | Weak USB chargers prevent boot/WiFi even if an LED lights up. Use the **official Pi 5 27 W USB-C PSU**. Check `vcgencmd get_throttled`. |
| **Imager** | Set hostname `mangablitz`, user `codingleo`, SSH, WiFi + **country code** in Raspberry Pi Imager advanced options. |
| **SSH password** | If auth fails, check whether the password includes a trailing character (e.g. comma) from Imager. |
| **SSD** | All downloads via `data` → `/mnt/ssd/data`. Docker won't start without SSD if `ssd-mount.conf` guard is installed. |
| **Docker DNS** | Apps talk as `qbittorrent`, `flaresolverr`, … — never `localhost` from inside containers. |
| **MAM `mam_id`** | Not in browser cookies (`uid`/`mbsc`). Create a session at MAM **Preferences → Security** → **View IP locked session cookie**. |
| **Prowlarr FlareSolverr** | Only for **torrent indexers** in Prowlarr settings. |
| **Suwayomi FlareSolverr** | Separate config; URL must be `http://flaresolverr:8191` (not `localhost`). Set in `docker-compose.yml` env vars. |
| **Suwayomi extensions** | v2.x ships **no extensions**. Add extension **store URL** (not a local file): Keiyoushi repo below. |
| **LazyLibrarian → qBit** | Host `qbittorrent`, port `8080`, user `admin`, password = your qBit WebUI password. |
| **2 GB RAM** | Full stack fits with swap (~500 MB free, ~600 MB swap typical). Watch `free -h` and qBit health. |
| **Tailscale** | Host install + browser login once; then `./scripts/tailscale-serve.sh` for Kavita HTTPS. |

## 0. Hardware & imaging

- Pi **5**, **2 GB** (full stack tested; 8 GB is README comfort target).
- **Official 27 W USB-C** power supply.
- SSD on USB 3, ext4, ~938 GB at `/mnt/ssd`.
- Flash **Raspberry Pi OS Lite 64-bit**, enable SSH + WiFi in Imager.

## 1. SSD mount (once per board)

```bash
# Find UUID (example: 71f180d4-69de-46b8-a464-8900abc2f07d)
lsblk -o NAME,UUID,MOUNTPOINT

sudo mkdir -p /mnt/ssd
echo 'UUID=<your-uuid> /mnt/ssd ext4 defaults,nofail 0 2' | sudo tee -a /etc/fstab
sudo mount -a
```

Docker SSD guard (`/etc/systemd/system/docker.service.d/ssd-mount.conf`):

```ini
[Unit]
RequiresMountsFor=/mnt/ssd
```

## 2. Deploy repo (from Mac)

```bash
# On Mac, with stack stopped if copying live DBs
rsync -avz --exclude data/ --exclude .git/ ./ codingleo@mangablitz.local:/srv/mangablitz/
```

On the Pi:

```bash
sudo mkdir -p /srv/mangablitz
sudo chown codingleo:codingleo /srv/mangablitz
cd /srv/mangablitz
ln -sfn /mnt/ssd/data data
mkdir -p /mnt/ssd/data/torrents/{books,comics,incomplete} /mnt/ssd/data/media/{manga,books,comics}
```

Install Docker if needed: `curl -fsSL https://get.docker.com | sh` and `sudo usermod -aG docker "$USER"`.

## 3. Environment

```bash
cp -n .env.example .env
# Pi: PUID/PGID usually 1000. KAVITA_PORT=5500 is fine (Mac .env may already set this).
```

## 4. Start stack

```bash
docker compose up -d
# or: make up
./scripts/bootstrap-pi.sh status   # quick health check
```

`docker-compose.yml` already wires Suwayomi:

- `EXTENSION_STORES` → Keiyoushi repo (Manga Plus, MangaDex, …)
- `FLARESOLVERR_URL=http://flaresolverr:8191`

## 5. Per-app first-run (secrets not in git)

### qBittorrent (:8080)

- User: `admin`. Set permanent password in WebUI.
- Default save path: `/data/torrents/books`, incomplete `/data/torrents/incomplete`.

### Prowlarr (:9696)

- User: `admin` (set on first visit).
- Settings → Download Clients → qBittorrent: host `qbittorrent`, port `8080`.

### MyAnonamouse (books)

1. MAM → [Preferences → Security](https://www.myanonamouse.net/preferences/index.php?view=security)
2. Create session for Pi IP (or ASN + dynamic seedbox).
3. Copy **`mam_id`** from **View IP locked session cookie** (not DevTools `uid`).
4. On Pi: `./scripts/add-mam-indexer.sh '<mam_id>'` or `make bootstrap-mam MAM_ID=...`

### BJ-Share (pt-BR mangás, HQs, e-books, audiobooks)

Prowlarr ships a `bjshare` definition (cookie login). It is an **extra** source next to MAM.

1. On bj-share.info: **Configurações → Agrupamento dos torrents → Desativar → Salvar**
   (Prowlarr can't parse grouped results).
2. Copy the full **Cookie** request header from a logged-in tab (DevTools → Network → any
   bj-share.info request). Cookies expire, so just re-run the script with a fresh one.
3. On the Pi: `./scripts/add-bjshare-indexer.sh '<cookie>'` or
   `make bootstrap-bjshare BJSHARE_COOKIE='...'`. This also adds BJ-Share to LazyLibrarian as
   an extra Torznab slot (`wire-lazylibrarian-bjshare.sh`, MAM stays in `Torznab_0`).
4. **Mangás** (pt-BR CBZ/CBR packs): LazyLibrarian's comic matching depends on ComicVine and
   misses most manga, so grab these by hand: Prowlarr → Search → filter BJ-Share → category
   *Books/Comics*. In qBittorrent, create a category **`manga`** with save path
   `/data/media/manga` (and **`comics`** → `/data/media/comics` for HQs) and add the torrent
   with that category. It seeds straight from the library folder, so there's no import step.
   Then run a Kavita scan.
5. BJ-Share enforces ratio and hit-and-run rules like MAM: **never delete a torrent before it
   has finished seeding.**

### LazyLibrarian (:5299) — ebooks / audiobooks (and some MAM comics)

- Config → Downloaders → qBittorrent: `qbittorrent:8080`, `admin`, **same password as qBit UI**.
- Torznab must point at **MyAnonamouse** in Prowlarr (indexer id **5**, not Nyaa id 1):
  `./scripts/wire-lazylibrarian-mam.sh` (runs automatically from `add-mam-indexer.sh`).
- **Wanted** does not search immediately unless you click **Manage → Wanted → Search**
  or set **Config → Processing → Book Search Interval** (script sets 60 min).
- Western **comic packs** (CBR/CBZ on MAM): use **LazyLibrarian Wanted** or drop files into
  `data/media/comics` manually.

### Suwayomi (:4567)

1. Browse → Extensions — see **[SUWAYOMI-EXTENSIONS.md](SUWAYOMI-EXTENSIONS.md)** for which
   sources to install (MangaDex, ComicK, Webtoons, manhwa/manhua scan groups).
2. Minimum: **MANGA Plus** + **MangaDex** from the Keiyoushi store.
3. Settings → Server: FlareSolverr enabled, `http://flaresolverr:8191`.
4. Downloads → `/data/media/manga` (CBZ).
5. If catalog 403s: FlareSolverr + `FLARESOLVERR_AS_RESPONSE_FALLBACK=true` (in compose).

Manual extension store URL (if UI asks):

```text
https://raw.githubusercontent.com/keiyoushi/extensions/repo/index.min.json
```

### Kavita (:5500 or :5000)

- First admin or restore `kavita-config/` from backup.
- Libraries: `/manga`, `/books`, `/comics` (container paths).
- **Does not auto-sync** — after LazyLibrarian / Suwayomi downloads, run
  `./scripts/scan-library.sh` then `KAVITA_PASS='...' ./scripts/kavita-scan.sh`
  (or UI → Settings → Libraries → Scan All). Folder watching alone is unreliable on
  Docker bind mounts; last full scan may be days old if you never triggered one.

### Tailscale (optional)

```bash
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up    # open browser auth URL
./scripts/tailscale-serve.sh
```

## 6. Memory modes (2 GB)

| Mode | Command | What's running |
|------|---------|----------------|
| Books only | `scripts/mode.sh books` | Kavita, qBit, Prowlarr, LL, FlareSolverr |
| Manga only | `scripts/mode.sh manga` | Kavita, qBit, Suwayomi |
| **Everything** | `docker compose up -d` | All services (swap expected) |

Always-on for MAM ratio: **Kavita + qBittorrent**.

## 7. Service URLs (LAN)

| Service | URL |
|---------|-----|
| Kavita | http://mangablitz.local:5500 |
| qBittorrent | http://mangablitz.local:8080 |
| Prowlarr | http://mangablitz.local:9696 |
| LazyLibrarian | http://mangablitz.local:5299 |
| Suwayomi | http://mangablitz.local:4567 |

## 8. Official Manga Plus without Suwayomi

From Mac or Pi (needs Python `mloader`):

```bash
make download URL=https://mangaplus.shueisha.co.jp/titles/100017 LAST=1
```

CBZ lands in `data/media/manga`.

## 9. Verify

```bash
./scripts/bootstrap-pi.sh status
ping -c2 mangablitz.local
vcgencmd get_throttled    # expect 0x0 when PSU is good
```
