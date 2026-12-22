#!/usr/bin/env bash
# Render the five App Store marketing images from real captures (see README.md).
#   render.sh <capture folder> <output folder>
# Capture folder: 01-map.jpeg 03-list.jpeg 05-maps.jpeg (iPhone), kanazawa-list.jpeg, kanazawa-map-dark.jpeg.
# Writes 6.9" (1320x2868) and 6.3" (1206x2622) JPEGs without alpha, plus preview.jpg.
set -euo pipefail
src=$(cd "$1" && pwd); out=$(mkdir -p "$2" && cd "$2" && pwd)
here=$(cd "$(dirname "$0")" && pwd)
icon="$here/../../../../apps/apple/MannerPath/MannerPath/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
chrome="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
tmp=$(mktemp -d)
for f in 01-map.jpeg 03-list.jpeg 05-maps.jpeg kanazawa-list.jpeg kanazawa-map-dark.jpeg; do
  [ -f "$src/$f" ] || echo "PLACEHOLDER: $f missing; its slide shows a capture-pending frame" >&2
done
for size in 1320x2868 1206x2622; do
  w=${size%x*}; h=${size#*x}
  mkdir -p "$out/$size"
  for n in 1 2 3 4 5; do
    rm -f "$tmp/$n.png"
    "$chrome" --headless=new --user-data-dir="$tmp/profile" --no-first-run --disable-gpu --hide-scrollbars --force-device-scale-factor=1 \
      --allow-file-access-from-files --virtual-time-budget=3000 --window-size="$w,$h" \
      --screenshot="$tmp/$n.png" "file://$here/template.html?n=$n&src=$src&icon=$(cd "$(dirname "$icon")" && pwd)/AppIcon.png" \
      >/dev/null 2>&1 || true  # Chrome can exit non-zero in teardown after writing; the file check decides.
    rm -f "$tmp/profile/SingletonLock"
    [ -s "$tmp/$n.png" ] || { echo "Chrome wrote no image for $size slide $n" >&2; exit 1; }
    sips -s format jpeg -s formatOptions 92 "$tmp/$n.png" --out "$out/$size/0$n.jpeg" >/dev/null
    got=$(sips -g pixelWidth -g pixelHeight "$out/$size/0$n.jpeg" | awk '/pixel/{printf $2" "}')
    [ "$got" = "$w $h " ] || { echo "size mismatch for $size/0$n: $got" >&2; exit 1; }
  done
done
rm -rf "$tmp"
echo "rendered to $out"
