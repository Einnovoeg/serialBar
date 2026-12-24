#!/usr/bin/env bash
# Packages build/serialBar.app as the release zip and prints its SHA-256.
#
# Every timestamp is fixed and extended attributes are stripped, so the same
# app bundle always produces the same archive bytes and the same SHA-256.
#
# Usage: ./scripts/package-app.sh [output.zip]
#   default output: dist/serialBar-1.0-macOS.zip
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/build/serialBar.app"
OUT="${1:-$ROOT/dist/serialBar-1.0-macOS.zip}"

if [ ! -d "$APP" ]; then
    echo "No app bundle at $APP. Run ./scripts/build-app.sh first." >&2
    exit 1
fi

# One fixed timestamp for every entry: 2026-01-01 00:00:00 UTC.
find "$APP" -exec touch -h -t 202601010000 {} +

# Extended attributes (Finder info, quarantine, provenance) are not part of
# the code signature and would leak into the archive as __MACOSX metadata.
xattr -cr "$APP"
find "$APP" -name ".DS_Store" -delete

mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"

# -X: no extra attributes or timestamps beyond the fixed mtime
# -D: no directory entries
# -y: keep symlinks as symlinks
(
    cd "$ROOT/build"
    zip -q -r -X -D -y "$OUT" "serialBar.app"
)

echo "Packaged $OUT"
shasum -a 256 "$OUT"
