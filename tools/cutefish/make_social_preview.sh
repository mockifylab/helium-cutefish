#!/usr/bin/env bash
# Copyright 2026 The Helium Authors
# You can use, redistribute, and/or modify this source code under
# the terms of the GPL-3.0 license that can be found in the LICENSE file.
#
# Builds docs/images/social-preview.png (1280x640) out of the screenshots in
# docs/screenshots/.  Nothing is invented: every pixel of browser UI in the card
# is a real capture from docs/RENDERING.md, and the version and the engine string
# are read from the tree, not typed in.
#
#   ./tools/cutefish/make_social_preview.sh [output.png]
#
# GitHub has no API for this image (REST /social-preview and a social-preview
# GraphQL mutation both 404 for a repository token), so it is uploaded by hand:
# repository -> Settings -> General -> Social preview.

set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
shots="$root/docs/screenshots"
out="${1:-$root/docs/images/social-preview.png}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

for f in 10-window-light.png 11-window-dark.png 14-tabstrip-ab.png; do
    [ -f "$shots/$f" ] || { echo "missing $shots/$f" >&2; exit 1; }
done

# read from the tree so the card cannot drift from what is actually built
major="$(cat "$root/helium-chromium/version.txt")"
chrome="$(cut -d. -f1 "$root/helium-chromium/chromium_version.txt")"
minor=$((chrome - 136))                                  # helium_version.py's own mapping
patch="$(cat "$root/helium-chromium/revision.txt")"
platform="$(cat "$root/revision.txt")"
chromium_full="$(cat "$root/helium-chromium/chromium_version.txt")"
version="$major.$minor.$patch.$platform"

title="Helium — Cutefish Edition"
sub1="Helium $version · Chromium $chromium_full"
sub2="patched Chromium Views, not a theme and not an extension"
sub3="AppImage · .deb · tarball, built by GitHub Actions"
repo="github.com/mockifylab/helium-cutefish"

# scale the captures once, then composite
convert "$shots/11-window-dark.png"  -resize 500x312 "$tmp/dark.png"
convert "$shots/10-window-light.png" -resize 384x240 "$tmp/light.png"
convert "$shots/14-tabstrip-ab.png"  -resize 640x128 "$tmp/strip.png"

convert -size 1280x640 xc:'#17171a' \
    -stroke '#3a3a42' -strokewidth 1 \
    -draw "rectangle 739,39 1240,352" \
    -draw "rectangle 47,379 432,621" \
    -draw "rectangle 459,459 1100,588" \
    +stroke "$tmp/base.png"

# geometry: dark top-right, light bottom-left, the A/B strip across the bottom-right
convert "$tmp/base.png" \
    \( "$tmp/dark.png"  \) -geometry +740+40  -composite \
    \( "$tmp/light.png" \) -geometry +48+380  -composite \
    \( "$tmp/strip.png" \) -geometry +460+460 -composite \
    -font DejaVu-Sans-Bold -pointsize 46 -fill '#f2f2f5' -annotate +48+104 "$title" \
    -stroke '#8a1314' -strokewidth 3 -draw "line 48,124 330,124" +stroke \
    -font DejaVu-Sans -pointsize 21 -fill '#b6b6bf' -annotate +48+168 "$sub1" \
    -font DejaVu-Sans -pointsize 21 -fill '#9a9aa4' -annotate +48+202 "$sub2" \
    -font DejaVu-Sans -pointsize 21 -fill '#82828c' -annotate +48+236 "$sub3" \
    -font DejaVu-Sans -pointsize 16 -fill '#6f6f78' -gravity SouthEast -annotate +24+16 "$repo" \
    "$out"

identify -format "%f %wx%h %b\n" "$out"
