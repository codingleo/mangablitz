# Suwayomi extensions — manga, manhwa, manhua

Which Keiyoushi extensions to install in Suwayomi for the widest English catalog.
Setup (store URL, FlareSolverr, download path) is in [PI-BOOTSTRAP.md](PI-BOOTSTRAP.md) § Suwayomi.

## Terminology

| Term | Origin | Typical style |
|------|--------|----------------|
| **Manga** | Japan | Japanese comics |
| **Manhwa** | Korea | Korean comics (often vertical webtoons) |
| **Manhua** | China | Chinese comics |

All three are available in English via scanlations or official simulpub in the same
extension ecosystem.

## Extension store

Suwayomi v2.x ships **no built-in extensions**. The stack wires Keiyoushi in
`docker-compose.yml`:

```text
https://raw.githubusercontent.com/keiyoushi/extensions/repo/index.min.json
```

Browse the searchable catalog: [keiyoushi.github.io/extensions](https://keiyoushi.github.io/extensions/)
(filter by `en` or `all`).

In Suwayomi: **Browse → Extensions** → filter **English** and **All languages**.

## Install these first

You do not need dozens of extensions — a small core set covers most titles.

### Mega-library (install first)

| Extension | Why |
|-----------|-----|
| **MangaDex** | Largest single catalog: manga, manhwa, manhua, many languages including English. |

If you only add one extension besides MANGA Plus, make it **MangaDex**.

### Official / legal (free simulpub)

| Extension | Content |
|-----------|---------|
| **MANGA Plus** | Shueisha — *One Piece*, *Jujutsu Kaisen*, *Chainsaw Man*, etc. |
| **Webtoons** | Official Korean webtoons in English |

### Manhwa in English (Korean)

| Extension | Notes |
|-----------|-------|
| **ComicK** | Huge aggregator, fast, good uptime — strong manhwa/manhua overlap |
| **Asura Scans** | Popular scan group; manhwa + manhua |
| **Reaper Scans** | Overlaps Asura; useful backup |
| **Flame Scans** | Another reliable group |
| **Toonily** | Manhwa-focused site |
| **Luminous Scans** | Backup when others lag |

Pick **ComicK + one or two scan groups** (e.g. Asura + Reaper), not every group.

### Manhua in English (Chinese)

| Extension | Notes |
|-----------|-------|
| **MangaDex** | Already covers a lot |
| **ComicK** | Good manhua coverage |
| **Asura Scans** | Also does manhua |
| **ManhuaUS** | Dedicated manhua (if listed in your store) |

### Backup aggregators (sites die often)

| Extension | Notes |
|-----------|-------|
| **MangaKatana** | Reliable aggregator |
| **MangaFire** | Broad catalog |
| **Batoto** | Multi-source aggregator |
| **AllManga** | Another broad indexer |

Install **one or two** as fallbacks, not the whole list.

## Recommended minimal set (Pi / mangablitz)

Six extensions for high coverage without drowning Kavita in duplicates:

1. **MANGA Plus** — official Shueisha simulpub
2. **MangaDex** — broadest catalog
3. **ComicK** — fast aggregator (manhwa/manhua/manga)
4. **Webtoons** — official webtoons
5. **Asura Scans** — popular scanlations
6. **MangaKatana** or **MangaFire** — backup when a site goes down

Covers Japanese manga, Korean manhwa, Chinese manhua, official simulpub, and official
webtoons.

## Suwayomi workflow

1. **Browse → Extensions** — install from the list above.
2. **Global search** — the same series often exists on 3+ sources; pick the one with the
   newest chapters.
3. **Downloads** — path `/data/media/manga` (CBZ) → Kavita manga library.
4. **FlareSolverr** — many sources use Cloudflare. The stack sets
   `http://flaresolverr:8191` in compose (separate from Prowlarr's FlareSolverr setting).
   If a catalog returns **403**, confirm FlareSolverr is enabled in Suwayomi Settings →
   Server and that `FLARESOLVERR_AS_RESPONSE_FALLBACK=true` is in compose.
5. **Update extensions** periodically — sites change; Keiyoushi ships fixes.

## Caveats

- **Overlap** — MangaDex + ComicK + Asura may all host the same title. Pick one source per
  series to avoid duplicate files in Kavita.
- **Site death** — Extensions break when sites change layout. Update extensions from the
  Keiyoushi store when search or chapters fail.
- **NSFW** — Some extensions are flagged adult in the store; toggle the filter to hide them.
- **Keiyoushi version gate** — Newer Keiyoushi builds target Mihon 0.20.1+. If the store
  shows **Outdated App**, Suwayomi/Tachidesk may need an image update for the full catalog.
  Core extensions (MangaDex, MANGA Plus) usually still work.

## Related

- Books via torrent: Prowlarr + LazyLibrarian + MAM — not Suwayomi ([PI-BOOTSTRAP.md](PI-BOOTSTRAP.md) § MAM).
- One-off Manga Plus download without Suwayomi: `make download URL=... LAST=1` (see PI-BOOTSTRAP § 8).
