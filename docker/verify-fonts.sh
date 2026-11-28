#!/bin/sh
# Verify preloaded Carto fonts against the SHA-256 manifest.
set -u

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MANIFEST="${FONT_MANIFEST:-$HERE/fonts.manifest}"
ROOT="${1:-.osm-carto}"
STATUS=0

while IFS='|' read -r url relative expected member; do
    case "$url" in ''|\#*) continue ;; esac

    file="$ROOT/$relative"
    if [ ! -f "$file" ]; then
        echo "[missing] $relative"
        STATUS=1
        continue
    fi
    if [ -z "$expected" ]; then
        echo "[unverified] $relative (no pinned SHA-256)"
        STATUS=1
        continue
    fi

    actual=$(sha256sum "$file" | awk '{print $1}')
    if [ "$actual" != "$expected" ]; then
        echo "[mismatch] $relative"
        echo "  expected: $expected"
        echo "  actual:   $actual"
        STATUS=1
        continue
    fi

    echo "[ok] $relative"
done < "$MANIFEST"

exit "$STATUS"
