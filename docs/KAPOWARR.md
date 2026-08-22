# Kapowarr — Western comics (Marvel, DC, etc.)

Kapowarr manages **comic volumes** (ComicVine metadata) and downloads via **GetComics**
and related DDL hosts — not via Prowlarr or MyAnonamouse.

For MAM torrent comics/books use **LazyLibrarian** ([PI-BOOTSTRAP.md](PI-BOOTSTRAP.md) § MAM).
For manga use **Suwayomi** ([SUWAYOMI-EXTENSIONS.md](SUWAYOMI-EXTENSIONS.md)).

## What Kapowarr can and cannot do

| Capability | Supported? |
|------------|------------|
| Search / manual search in UI | Yes — **GetComics** (shown as indexer in results) |
| DDL: Mega, Pixeldrain, MediaFire, WeTransfer | Yes — built-in clients |
| Torrents from GetComics pages | Yes — via **qBittorrent** (Settings → Download Clients) |
| Prowlarr / Torznab / MAM indexers | **No** — [open Prowlarr request](https://github.com/Prowlarr/Prowlarr/issues/2647) |
| Auto-sync indexers from Prowlarr | **No** |

## Paths (mangablitz stack)

| Setting | Value |
|---------|--------|
| Root folder | `/data/media/comics` |
| Download staging | `/data/torrents/comics` |
| Kavita library | **Comic** → container path `/comics` |

After imports: **scan Kavita** ([AGENTS.md](../AGENTS.md) § Kavita does not auto-sync).

## First-run wiring (:5656)

1. **ComicVine API key** — Settings → General (required for metadata).
2. **Root folder** — `/data/media/comics`.
3. **Download folder** — `/data/torrents/comics`.
4. **FlareSolverr** — Settings → **General** → FlareSolverr Base URL:
   `http://flaresolverr:8191` (no trailing `/v1`). **Do not** put this in the Proxy
   section — Proxy Host must stay empty unless you use a real HTTP proxy.
5. **qBittorrent** — host `qbittorrent`, port `8080`, user `admin`, WebUI password.
6. **Seeding handling** — **Copy** (comics available while torrents seed for MAM ratio
   on other torrents; Kapowarr torrents are usually GetComics, not MAM).

Or on the Pi: `./scripts/bootstrap-kapowarr.sh` (FlareSolverr URL + concurrent DDL defaults).

## Recommended settings

| Setting | Suggested | Why |
|---------|-----------|-----|
| FlareSolverr Base URL | `http://flaresolverr:8191` | Avoid Cloudflare blocks on GetComics |
| Concurrent Direct Downloads | `3`–`5` | Bulk manual grabs stall at `1` |
| Service preference | Mega, Pixeldrain, …, **GetComics (torrent)** | Fallback when DDL fails |
| Seeding handling | Copy | Read comics without waiting for seed completion |

## Manual search tips

- Results are **only from GetComics** — no extra indexers to add in Kapowarr today.
- **🚫 / blocked rows** — often wrong series (e.g. *Batman Absolution* vs *Absolute Batman*)
  or URLs on the **blocklist** after a failed download. Clear in Settings → Blocklist to retry.
- Pick rows matching the **correct series and year**; TPB vs single-issue matters.
- Check **Activity** for failed downloads and which service (Mega, Pixeldrain, torrent) failed.

## Comics from MyAnonamouse

MAM CBR/CBZ packs → **LazyLibrarian** (Torznab → Prowlarr MAM indexer id 5):

```bash
./scripts/wire-lazylibrarian-mam.sh   # if Torznab points at Nyaa by mistake
```

Series monitoring for Western comics stays in **Kapowarr**, not LazyLibrarian Wanted.

## Troubleshooting

| Symptom | Check |
|---------|--------|
| FlareSolverr save fails / “invalid value” | Clear **Proxy** fields (empty host; port not 8080). URL is **General** → FlareSolverr only. Or `./scripts/bootstrap-kapowarr.sh` |
| Manual search finds nothing | ComicVine key; FlareSolverr URL; GetComics up |
| Some issues never download | Settings → **Blocklist**; try another row in manual search |
| Torrent option fails | qBittorrent client in Kapowarr; host `qbittorrent:8080` |
| Files on disk but not in Kavita | Run `./scripts/kavita-scan.sh` (Comic library) |
| LL UI overwrote MAM Torznab | `./scripts/wire-lazylibrarian-mam.sh` (stop LL first if needed) |

Docs: [Kapowarr settings](https://casvt.github.io/Kapowarr/settings/download/).
