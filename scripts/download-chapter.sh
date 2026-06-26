#!/usr/bin/env bash
set -euo pipefail

# download-chapter.sh
# Wrapper around mloader (https://github.com/hurlenko/mloader)
# Downloads chapter(s) from Manga Plus and moves resulting .cbz into storage/manga/
#
# Usage:
#   ./scripts/download-chapter.sh <url-or-id> [--last | --begin N --end N ...]
# Examples:
#   ./scripts/download-chapter.sh https://mangaplus.shueisha.co.jp/titles/100017 --last
#   ./scripts/download-chapter.sh 100017 --begin 1 --end 1

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DOWNLOADS_DIR="${PROJECT_ROOT}/downloads"
# Official Manga Plus downloads land directly in the Kavita-served media dir.
STORAGE_MANGA="${PROJECT_ROOT}/data/media/manga"

URL="${1:-}"
shift || true
EXTRA_ARGS=("$@")

if [[ -z "${URL}" ]]; then
  echo "Usage: $0 <manga-plus-url-or-id> [mloader-args...]"
  echo "Example: $0 https://mangaplus.shueisha.co.jp/titles/100017 --last"
  exit 1
fi

echo "==> Ensuring downloads and storage dirs exist"
mkdir -p "${DOWNLOADS_DIR}" "${STORAGE_MANGA}"

echo "==> Checking for mloader (pip)"
if ! command -v mloader >/dev/null 2>&1; then
  # Try common locations on macOS (Homebrew python, user site, Library/Python)
  for cand in \
    "$HOME/Library/Python/3.13/bin/mloader" \
    "$HOME/Library/Python/3.12/bin/mloader" \
    "$HOME/Library/Python/3.11/bin/mloader" \
    "$HOME/.local/bin/mloader" \
    "$(python3 -c 'import site,sys; print(site.USER_BASE+"/bin/mloader")' 2>/dev/null || true)"; do
    if [[ -x "$cand" ]]; then
      export PATH="$(dirname "$cand"):$PATH"
      break
    fi
  done
fi

if ! command -v mloader >/dev/null 2>&1; then
  echo "mloader not found in PATH. Installing via pip (with --break-system-packages for PEP 668 envs)..."
  if command -v pip3 >/dev/null 2>&1; then
    pip3 install --user --break-system-packages mloader || pip3 install --user mloader
  else
    pip install --user --break-system-packages mloader || pip install --user mloader
  fi
  # Re-detect
  for cand in "$HOME/Library/Python/"*/bin/mloader "$HOME/.local/bin/mloader"; do
    if [[ -x "$cand" ]]; then
      export PATH="$(dirname "$cand"):$PATH"
      break
    fi
  done
fi

echo "==> mloader version:"
mloader --version || true

echo "==> Running mloader for: ${URL} ${EXTRA_ARGS[*]:-}"
# mloader writes to the --out dir (creates subfolders per title)
mloader "${URL}" --out "${DOWNLOADS_DIR}" "${EXTRA_ARGS[@]:-}"

echo "==> Moving any produced .cbz files into data/media/manga/"
# Find .cbz files (mloader typically puts them under title/chapter subdirs)
found=0
while IFS= read -r -d '' cbz; do
  dest="${STORAGE_MANGA}/$(basename "${cbz}")"
  if [[ -f "${dest}" ]]; then
    echo "  - Skipping existing: $(basename "${cbz}")"
  else
    mv -n "${cbz}" "${dest}"
    echo "  - Moved: $(basename "${cbz}")"
  fi
  found=1
done < <(find "${DOWNLOADS_DIR}" -type f -name "*.cbz" -print0 2>/dev/null)

if [[ "${found}" -eq 0 ]]; then
  echo "No .cbz files found after download (may be rate limited, login required, or already downloaded)."
  echo "Check ${DOWNLOADS_DIR} for partial results."
  if [ "${DEMO_PLACEHOLDER:-0}" = "1" ]; then
    export STORAGE_MANGA
    python3 - <<'PY'
import zipfile, os
out_dir = os.environ.get("STORAGE_MANGA") or "data/media/manga"
os.makedirs(out_dir, exist_ok=True)
png_bytes = (b'\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01\x08\x02\x00\x00\x00\x90wS\xde\x00\x00\x00\x0cIDATx\x9cc\xf8\x0f\x00\x00\x01\x01\x00\x05\xfe\xdc\xdc\x00\x00\x00\x00IEND\xaeB`\x82')
cbz_path = os.path.join(out_dir, "demo-placeholder.cbz")
with zipfile.ZipFile(cbz_path, "w", compression=zipfile.ZIP_STORED) as z:
    z.writestr("001.png", png_bytes)
    z.writestr("ComicInfo.xml", b'<?xml version="1.0"?><ComicInfo><Title>Demo Placeholder</Title></ComicInfo>')
print("Created demo-placeholder.cbz (DEMO_PLACEHOLDER=1)")
PY
  fi
  ls -l "${STORAGE_MANGA}" 2>/dev/null | tail -3
else
  echo "==> Done. Files are in data/media/manga/"
  ls -l "${STORAGE_MANGA}" | tail -5
fi

echo "Next step: In Kavita UI at http://localhost:5000, go to the manga library and click 'Scan' or 'Refresh'."
