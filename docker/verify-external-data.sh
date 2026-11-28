#!/bin/sh
# Verify that every external-data archive exists and matches its pinned hash.
set -u

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MANIFEST="${ASSET_MANIFEST:-$HERE/external-data.manifest}"
ROOT="${1:-.osm-carto}"
STATUS=0

while IFS='|' read -r url relative expected; do
    case "$url" in ''|\#*) continue ;; esac

    file="$ROOT/$relative"
    if [ ! -f "$file" ]; then
        echo "[missing] $relative"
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
