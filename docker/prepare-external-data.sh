#!/bin/sh
# Download external-data archives only when missing or SHA-256 mismatched.
set -eu

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MANIFEST="${ASSET_MANIFEST:-$HERE/external-data.manifest}"
ROOT="${ASSET_ROOT:-.osm-carto}"

while IFS='|' read -r url relative expected; do
    case "$url" in ''|\#*) continue ;; esac

    dest="$ROOT/$relative"

    if [ -f "$dest" ]; then
        actual=$(sha256sum "$dest" | awk '{print $1}')
        if [ "$actual" = "$expected" ]; then
            echo "[ok] $relative (SHA-256 matches, download skipped)"
            continue
        fi

        backup="$dest.invalid-$(date +%Y%m%d%H%M%S)"
        echo "[mismatch] $relative"
        echo "  expected: $expected"
        echo "  actual:   $actual"
        mv "$dest" "$backup"
        echo "  previous file preserved as $backup"
    fi

    mkdir -p "$(dirname "$dest")"
    partial="$dest.part"
    rm -f "$partial"

    echo "[download] $url"
    curl -fL --retry 5 --connect-timeout 15 -o "$partial" "$url"

    actual=$(sha256sum "$partial" | awk '{print $1}')
    if [ "$actual" != "$expected" ]; then
        rm -f "$partial"
        echo "ERROR: downloaded $relative has unexpected SHA-256" >&2
        echo "  expected: $expected" >&2
        echo "  actual:   $actual" >&2
        exit 1
    fi

    mv "$partial" "$dest"
    echo "[verified] $relative"
done < "$MANIFEST"
