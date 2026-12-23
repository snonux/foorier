#!/usr/bin/env bash
# Renders every icon from linux/packaging/org.snonux.foorier.svg (make icons).
set -euo pipefail
cd "$(dirname "$0")/.."
svg=linux/packaging/org.snonux.foorier.svg
res=android/app/src/main/res
store=fastlane/metadata/android/en-US/images
render() { magick -background none -density 384 "$1" -resize "$2x$2" "$3"; }

mkdir -p linux/packaging/icons "$store"
for size in 16 24 32 48 64 128 256 512; do render $svg $size linux/packaging/icons/$size.png; done
for d in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do
  render $svg "${d#*:}" "$res/mipmap-${d%%:*}/ic_launcher.png"
done
cp linux/packaging/icons/512.png "$store/icon.png"

# Android's adaptive icon: the drawing without its tile. Launchers show the
# middle two thirds, so the tile's 224 units become 336, and what touches the
# tile's edge goes on to the new one.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
python3 - $svg "$work/foreground.svg" <<'PY'
import re, sys
svg = open(sys.argv[1]).read()
svg = re.sub(r'\n  <rect x="16"[^>]*/>', '', svg).replace(' clip-path="url(#tile)"', '')
svg = svg.replace('width="256" height="256" viewBox="0 0 256 256"', 'width="336" height="336" viewBox="-40 -40 336 336"')
svg = re.sub(r'(<rect x="\d+" y="\d+" width="18" height=")(\d+)', lambda m: m[1] + str(int(m[2]) + 60), svg)
svg = svg.replace('M10 186 C', 'M-50 186 L 10 186 C').replace('250 176"', '250 176 L 310 176"')
open(sys.argv[2], 'w').write(svg)
PY
render "$work/foreground.svg" 432 $res/drawable-nodpi/ic_launcher_foreground.png
