#!/usr/bin/env bash
set -euo pipefail

# scan-library.sh
# Compare on-disk media vs Kavita index; verify container mounts.
#
# Safe to run whether Kavita is up or not (will show error if down).

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COMPOSE="docker compose"

count_files() {
  find "$1" -type f 2>/dev/null | wc -l | tr -d ' '
}

echo "==> mangablitz library sync check"
echo "Project root: ${PROJECT_ROOT}"
echo ""

manga_disk=$(count_files "${PROJECT_ROOT}/data/media/manga")
books_disk=$(count_files "${PROJECT_ROOT}/data/media/books")
comics_disk=$(count_files "${PROJECT_ROOT}/data/media/comics")
torrents_books=$(count_files "${PROJECT_ROOT}/data/torrents/books")

echo "=== On disk (host data/) ==="
echo "  media/manga:  ${manga_disk} files"
echo "  media/books:  ${books_disk} files"
echo "  media/comics: ${comics_disk} files"
echo "  torrents/books (download staging): ${torrents_books} files"
if [[ "${torrents_books}" -gt 0 ]]; then
  echo "  NOTE: torrents/books are for qBit seeding; Kavita reads media/books after LL import."
fi
echo ""

db="${PROJECT_ROOT}/kavita-config/kavita.db"
if [[ -f "$db" ]]; then
  echo "=== Kavita index (kavita-config/kavita.db) ==="
  python3 - "$db" <<'PY'
import sqlite3, sys
db = sys.argv[1]
c = sqlite3.connect(db)
libs = {r[0]: (r[1], r[2], r[3]) for r in c.execute(
    "SELECT Id, Name, Type, LastScanned FROM Library")}
for lid, (name, typ, last) in libs.items():
    series = c.execute("SELECT COUNT(*) FROM Series WHERE LibraryId=?", (lid,)).fetchone()[0]
    files = c.execute("""
        SELECT COUNT(m.Id) FROM MangaFile m
        JOIN Chapter ch ON m.ChapterId=ch.Id
        JOIN Volume v ON ch.VolumeId=v.Id
        JOIN Series s ON v.SeriesId=s.Id
        WHERE s.LibraryId=?""", (lid,)).fetchone()[0]
    print(f"  {name} (id={lid}): {series} series, {files} files indexed — last scan {last}")
c.close()
PY
  echo ""
fi

if ! ${COMPOSE} ps --services 2>/dev/null | grep -q kavita; then
  echo "Kavita container not running. Start with: docker compose up -d"
  exit 0
fi

echo "=== Inside Kavita container (mount check) ==="
for spec in manga:/manga books:/books comics:/comics; do
  name="${spec%%:*}"
  path="${spec#*:}"
  n=$(${COMPOSE} exec -T kavita sh -c "find ${path} -type f 2>/dev/null | wc -l" | tr -d ' ')
  echo "  ${path} (${name}): ${n} files visible"
done

echo ""
echo "Kavita does NOT auto-sync when LazyLibrarian / Suwayomi / Kapowarr add files."
echo "If on-disk counts >> indexed counts, run a library scan:"
echo "  UI: Settings → Libraries → Scan Library (each library, or Scan All)"
echo "  CLI: KAVITA_PASS='...' ./scripts/kavita-scan.sh"
echo "  Or:  make scan-kavita KAVITA_PASS='...'"
echo ""
echo "Mount verification complete."
