# Phase 2 — Migrate to Raspberry Pi + 1TB SSD

The stack was built to be **lift-and-shift portable**: every path is
container-internal (`/data`, `/config`) and every cross-service address is a
container name (`qbittorrent:8080`, `http://flaresolverr:8191`). So your entire
configuration — Prowlarr indexers, qBittorrent, Kapowarr's ComicVine key + root
folder, Suwayomi extensions, Kavita libraries + read progress — moves with the
`config/` directory. **Near-zero re-wiring.**

## 0. Prep the Pi
- Raspberry Pi 5 (8GB) + the 1TB SSD over USB 3 (SSD strongly preferred over flash).
- Flash **Raspberry Pi OS Lite (64-bit / arm64)**, enable SSH.
- Mount the SSD by UUID in `/etc/fstab` at e.g. `/mnt/ssd`.
- Install Docker + Compose:
  ```bash
  curl -fsSL https://get.docker.com | sh
  sudo usermod -aG docker "$USER"   # re-login after this
  ```

## 1. Copy the project (lift-and-shift)
On the **Mac**, with the stack stopped (`make down`) so databases are quiesced:
```bash
# Project + config/ (the brains). NOT data/ — re-download media on the Pi,
# or rsync it separately/overnight if you want to carry it over.
rsync -avz --exclude data/ ./ pi@<pi-ip>:/srv/mangablitz/
```
> Stopping first matters: copying SQLite files (Prowlarr/Kapowarr/Suwayomi) while
> running can capture a half-written WAL. `make down` → rsync → done.

## 2. Adjust `.env` on the Pi
```bash
cd /srv/mangablitz
nano .env
```
- `PUID` / `PGID` → the Pi user's `id -u` / `id -g` (usually `1000` / `1000`).
- `KAVITA_PORT=5000` (no macOS AirPlay to dodge on the Pi).
- Point the data root at the SSD — either symlink `ln -s /mnt/ssd/data ./data`
  or edit the compose volume base. Keep the internal `/data` layout identical.

## 3. Start
```bash
make up          # images are all arm64 multi-arch — they just pull
make ps
make urls
```
Everything should come up already-wired. Spot-check Prowlarr (indexers present),
Kapowarr (ComicVine key + root folder), Suwayomi (extensions installed),
Kavita (libraries + your read progress). If anything's missing, `make
bootstrap-prowlarr` re-adds the qBittorrent download client.

## 4. Remote access from iPhone/iPad — Tailscale + HTTPS
**Recommended: host-install Tailscale on the Pi** (simpler/faster than the container):
```bash
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up
# Serve Kavita over automatic-HTTPS on your tailnet:
sudo tailscale serve --bg 5000     # proxies https://<pi>.<tailnet>.ts.net -> Kavita
```
Install **Tailscale** on your iPhone + iPad, sign into the same tailnet, and
Kavita is reachable anywhere at `https://<pi-name>.<tailnet>.ts.net` — encrypted,
no router ports opened. (To expose it beyond your devices, `tailscale funnel`;
otherwise keep it tailnet-only, which is the safer default.)

> Prefer containers? `make remote-up` runs the bundled `tailscale` service
> instead (set `TS_AUTHKEY` in `.env`); it uses `config/tailscale-serve/serve.json`
> to publish Kavita on 443. Host-install is still the cleaner choice on a Pi.

## 5. Excellent iOS reading UX
Kavita serves **OPDS** + read-progress sync, so your place follows you across
devices. Best native apps (point each at your Tailscale HTTPS URL):
- **Panels** — gorgeous comic/manga reader (OPDS) → your Comics & Manga libraries.
- **Aidoku** or **Paperback** — native, Tachiyomi-style manga with progress sync;
  connect to **Suwayomi** (`:4567`) or Kavita.
- **Kavita web (PWA)** — "Add to Home Screen" for a universal fallback on both devices.
- EPUBs: Kavita's reader, or send to Apple Books / KOReader.

Enable Kavita **OPDS** under Settings → your user → OPDS to get the feed URL.

## 6. Operate
- **VPN for torrents:** `make vpn-up` (fill `VPN_*` in `.env`); then change the
  download-client host in Prowlarr/Kapowarr from `qbittorrent` to `gluetun`.
- **SSD space:** in qBittorrent set a share-ratio limit + "remove torrent on
  completion" so seeding torrents don't fill the 1TB (imported media is a
  hardlink and survives torrent removal). **Exception: private trackers** like
  MyAnonaMouse are ratio-based — do NOT auto-remove their torrents; keep them
  seeding (see §7).

## 7. qBittorrent peer port + MyAnonaMouse connectability
Private trackers reject and may IP-blacklist the default BitTorrent port. The
stack uses a non-default peer port and opens it on the router via UPnP — **no
VPN, no router admin panel needed** (the locked TIM Wizard router still has UPnP
enabled and the line is not behind CGNAT).

**Peer port:** set by `TORRENTING_PORT` in `.env` (default `56881`). Must stay
**out of the 6881–6999 range** — that's the original BitTorrent client's range,
blacklisted by MyAnonaMouse and others (error: *"Port 6881 is blacklisted"*,
plus a possible 48h IP block). The compose wires this single var into both the
qBittorrent `TORRENTING_PORT` env and the published host ports (TCP + UDP).

**Confirm there's no CGNAT** (required for any port-forward to work). Install
`miniupnpc` and list the IGD:
```bash
sudo apt-get install -y miniupnpc
upnpc -l | grep -E 'IGD|ExternalIPAddress'
```
If `ExternalIPAddress` matches `curl ifconfig.me`, you have a real public IP →
port forwarding works. If it's a `100.64.x.x` address, you're behind CGNAT —
use the VPN path (§6) or ask the ISP for a public IP instead.

**Open + keep the port open** (survives router reboots and the Pi's dynamic DHCP
IP). `scripts/upnp-port-forward.sh` re-adds the mapping; a systemd timer fires it
every ~20min and on boot:
```bash
sudo install -m755 scripts/upnp-port-forward.sh /usr/local/bin/upnp-port-forward.sh

sudo tee /etc/systemd/system/upnp-refresh.service >/dev/null <<'EOF'
[Unit]
Description=Refresh qBittorrent UPnP port mapping (tracker connectability)
After=network-online.target
Wants=network-online.target
[Service]
Type=oneshot
ExecStart=/usr/local/bin/upnp-port-forward.sh
EOF

sudo tee /etc/systemd/system/upnp-refresh.timer >/dev/null <<'EOF'
[Unit]
Description=Periodically refresh qBittorrent UPnP port mapping
[Timer]
OnBootSec=2min
OnUnitActiveSec=20min
Persistent=true
[Install]
WantedBy=timers.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable --now upnp-refresh.timer
```
Verify from **outside** the network: `curl https://ifconfig.co/port/56881` →
`{"reachable":true}`. MyAnonaMouse's own `Connectable` flag flips to *yes* on its
next connect-back check (minutes–hours after the port is open), not instantly.

**qBittorrent settings for ratio/bonus on MAM:**
- Disable torrent queueing (Options → BitTorrent) so all torrents seed at once,
  not just the active-uploads cap.
- Leave ratio / seeding-time limits **off** so MAM torrents seed 24/7 — needed
  to satisfy MAM's minimum seed time and avoid hit-and-run penalties.
- MAM awards **bonus points for seed time** (not just uploaded bytes), so a
  connectable box that seeds many/large torrents (audiobooks) builds ratio even
  with few leechers; convert points to upload credit in the MAM bonus store.

> **Indexer note:** only qBittorrent's *peer port* changed here. Prowlarr's MAM
> session (`mamId`, ASN-locked to the home connection) is untouched, and because
> we use UPnP rather than a VPN, there's no VPN ASN to whitelist as a seedbox.
- **Updates:** `make maintenance-up` runs Diun → notifies when images update
  (notify-only; you choose when to `make down && make up` to apply).
- **Backups:** `make backup` (or cron `scripts/backup-config.sh /mnt/ssd/backups`)
  — tarballs `config/` (the irreplaceable brains), not media.
