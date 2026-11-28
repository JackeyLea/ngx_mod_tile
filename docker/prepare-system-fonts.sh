#!/bin/sh
# Copy every installed TrueType/OpenType font into the Carto runtime font dir.
# Existing files are preserved so user-supplied fonts always take precedence.
set -eu

DEST="${1:-/opt/osm-carto/fonts}"
mkdir -p "$DEST"

for source in /usr/share/fonts/truetype /usr/share/fonts/opentype; do
    [ -d "$source" ] || continue
    find "$source" \
        -type f \( -name '*.ttf' -o -name '*.otf' -o -name '*.ttc' \) \
        ! -path '*/osmcarto/*' \
        -exec cp -n {} "$DEST/" \;
done

count=$(find "$DEST" -maxdepth 1 -type f \( -name '*.ttf' -o -name '*.otf' -o -name '*.ttc' \) | wc -l)
echo "[fonts] $count font files available in $DEST"
