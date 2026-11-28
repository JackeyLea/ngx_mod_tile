#!/bin/sh
# Prepare Carto fonts using a SHA-256 manifest.
# Empty manifest hashes are pinned once from an existing good file or a new download.
set -eu

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MANIFEST="${FONT_MANIFEST:-$HERE/fonts.manifest}"
ROOT="${FONT_ROOT:-.osm-carto}"
LINE=0

pin_hash() {
    line_number="$1"
    hash="$2"
    awk -v line="$line_number" -v hash="$hash" '
        BEGIN { FS=OFS="|" }
        NR==line { $3=hash }
        { print }
    ' "$MANIFEST" > "$MANIFEST.tmp"
    mv "$MANIFEST.tmp" "$MANIFEST"
}

while IFS='|' read -r url relative expected member; do
    LINE=$((LINE + 1))
    case "$url" in ''|\#*) continue ;; esac

    dest="$ROOT/$relative"

    if [ -f "$dest" ]; then
        actual=$(sha256sum "$dest" | awk '{print $1}')
        if [ -z "$expected" ]; then
            # Bootstrap a hash baseline from an explicitly supplied local file.
            pin_hash "$LINE" "$actual"
            echo "[pinned] $relative (existing file, download skipped)"
            continue
        fi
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
    if [ -n "$member" ]; then
        archive="$dest.archive"
        rm -f "$archive"
        curl -fL --retry 5 --connect-timeout 15 -o "$archive" "$url"
        unzip -p "$archive" "$member" > "$partial"
        rm -f "$archive"
    else
        curl -fL --retry 5 --connect-timeout 15 -o "$partial" "$url"
    fi

    actual=$(sha256sum "$partial" | awk '{print $1}')
    if [ -n "$expected" ] && [ "$actual" != "$expected" ]; then
        rm -f "$partial"
        echo "ERROR: downloaded $relative has unexpected SHA-256" >&2
        echo "  expected: $expected" >&2
        echo "  actual:   $actual" >&2
        exit 1
    fi

    mv "$partial" "$dest"
    pin_hash "$LINE" "$actual"
    echo "[verified] $relative"
done < "$MANIFEST"
