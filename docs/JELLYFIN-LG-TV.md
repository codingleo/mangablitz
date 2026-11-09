# Movies on the LG TV with Jellyfin

Jellyfin serves movies from the Pi's SSD to the LG Jellyfin app over the home
network. The TV decodes the video. The movie service is opt-in and runs on the
Linux Pi, alongside the existing MangaBlitz services.

Live setup completed on 2026-11-08: Jellyfin 12.4, Movies library, `admin` and `TV`
accounts, LAN/private-VPN access, and video transcoding disabled for both accounts.
One existing torrent movie was indexed, and a 1 MB authenticated original-file
stream was verified from the Mac. The user confirmed playback on the LG TV.
Private HTTPS access through Tailscale was then configured and tested from the Mac.

## Start on the Pi

From `/srv/mangablitz`, first verify that `/mnt/ssd` is mounted and `data` resolves
to `/mnt/ssd/data`. Do not start with a missing SSD: movie files and cache belong
on that disk, not the SD card.

```bash
mountpoint /mnt/ssd
readlink -f data
free -h
make movies-up
docker compose --profile movies ps jellyfin
curl -fsS http://127.0.0.1:8096/health
```

Only Jellyfin is started; the other containers are not recreated. The official
image runs as `PUID:PGID` (default `1000:1000`). Those IDs must have write access
to `config/jellyfin` and `data/cache/jellyfin`, and read access to the movies.
The service is limited to one CPU and requests a 768 MB RAM limit. The live Pi's
memory cgroup controller is currently disabled, so Docker cannot enforce the RAM
limit there. Monitor `free -h` during the first library scan and playback. On
hosts with memory accounting enabled, adjust `JELLYFIN_MEMORY_LIMIT` in `.env`
if needed after checking the whole stack's usage.

## First-run setup

1. On a computer on the same LAN, open `http://mangablitz.local:8096` (or use
   the Pi's current LAN IPv4 address if the name does not resolve).
2. Choose a language and create an administrator with a strong password.
3. Add a library with content type **Movies**, name **Movies**, and folders
   **`/movies`** and **`/movie-downloads`**. The second folder exposes existing
   torrent movie downloads without moving them. Choose the desired metadata language.
4. Keep remote access and automatic router port mapping disabled. Local TV
   playback does not need internet-facing ports or Tailscale changes.
5. In the dashboard, create a separate, non-administrator **TV** user. Under its
   media playback permissions, turn off **video playback that requires
   transcoding**. Keep playback without re-encoding enabled; audio conversion
   can remain enabled. Save the user settings.
6. Leave hardware acceleration disabled. For the Movies library, disable video
   preview/trickplay generation and chapter image extraction if enabled.

The Compose file alone does not disable transcoding: the TV user setting above
is required. An incompatible video will then fail playback instead of overloading
the Pi with video conversion. Audio conversion and container remuxing can still
occur without re-encoding the video.

## Add movies

Place completed movies in the SSD-backed directory, for example:

```text
/mnt/ssd/data/media/movies/
  Movie Title (2024)/
    Movie Title (2024).mkv
    Movie Title (2024).pt-BR.srt
```

For future manual downloads, qBittorrent's container path for this directory is
`/data/media/movies`. Its incomplete downloads should stay in the existing
incomplete directory. Do not move or delete existing seeding files manually;
use qBittorrent's Set Location when relocating a completed torrent and wait for
the operation to finish before scanning Jellyfin. No download automation or
tracker settings are changed by this setup.

Jellyfin mounts `/movies` and `/movie-downloads` read-only. Posters and metadata stay in its config,
and cache stays under `data/cache/jellyfin`. Scan the Movies library after adding
files if they do not appear automatically.

## Connect the LG TV

1. Connect the TV and Pi to the same home LAN; avoid an isolated guest network.
2. Install **Jellyfin** from the LG app store. Availability depends on the TV
   model, software version, and store region.
3. Add the server manually as **`http://<Pi-LAN-IP>:8096`**. The last recorded
   address is `192.168.1.205`; confirm it with `hostname -I` on the Pi before use.
   If `JELLYFIN_PORT` was changed, use that port instead.
4. Sign in as **TV**. Select original/highest playback quality.
5. Play a movie, then open the server dashboard on the computer. The session
   should show **Direct Play** or **Direct Stream** without video re-encoding.
6. If playback fails, try subtitles off, or external SRT subtitles, and inspect
   the selected video/audio formats. Codec support depends on the TV model.
   For HDR MKV issues, try the webOS client's force-remux-MKV-to-MP4 option if
   available; this changes the container without converting the video.

Ethernet to the Pi is preferable when available. Test a modest 1080p movie
before trying high-bitrate 4K content.

## Outside home: private VPN with Tailscale

The live Pi is already logged into Tailscale as **mangablitz-1**, VPN IPv4
**100.90.195.16**. An older, offline node named `mangablitz` also exists; use the
live address below.

1. On Android, install [Tailscale](https://tailscale.com/download/android) and
   connect it to the **same tailnet/account as the Pi**.
2. Install the Jellyfin Android app and add this server:
   **`https://mangablitz-1.tail2a24ea.ts.net:8443`**.
3. Sign in with the existing **TV** credentials. Choose original playback quality.
4. Turn off Wi-Fi, leave Tailscale connected, and try a movie over mobile data.
   Mac VPN login and original-file streaming were verified; this cellular test
   confirms the Android device and outside connection end to end.

Tailscale must stay connected on the viewing device. The HTTPS endpoint is private
to the tailnet, and no public router ports or Tailscale Funnel are enabled.
An IP fallback is `http://100.90.195.16:8096`, carried inside the encrypted VPN.

To restore the private HTTPS listener on the Pi if needed:

```bash
./scripts/tailscale-serve-jellyfin.sh
```

It serves Jellyfin on port **8443**, preserving Kavita on **443**, and persists
across reboots. It does not start the Jellyfin container; use `make movies-up`
first if necessary. To remove just this listener:

```bash
sudo tailscale serve --https=8443 off
```

In Jellyfin Networking, `LocalNetworkSubnets` includes the home subnet plus
`100.64.0.0/10` and `fd7a:115c:a1e0::/48`. `KnownProxies` includes `127.0.0.1`,
`::1`, and Docker gateway `172.18.0.1`. Check the gateway if the Docker network
changes, and restart Jellyfin after changing trusted proxies. Global remote
access and user remote access remain disabled: VPN devices are explicitly treated
as local. Settings backups are under `backups/jellyfin-vpn-*` on the Pi.

Video transcoding remains disabled, so the client needs to support the video's
format, and the home upload and mobile connection need sufficient bandwidth
for original quality. Audio conversion/remuxing remain available.

## Checks and stopping

```bash
docker stats --no-stream
free -h
docker compose --profile movies logs --tail 80 jellyfin
make movies-down
```

`make movies-down` stops Jellyfin and keeps its library, settings, and movies.
Start it again with `make movies-up`. `docker compose down` stops the whole stack,
including Jellyfin; `make up` alone does not restart the opt-in movie service.

References: [official container setup](https://jellyfin.org/docs/general/installation/container/),
[webOS client](https://github.com/jellyfin/jellyfin-webos),
[codec and subtitle compatibility](https://jellyfin.org/docs/general/clients/codec-support/).
