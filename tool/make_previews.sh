#!/usr/bin/env bash
# Draws the gallery's still pictures into assets/previews/ from the scenes
# themselves. Run it (make previews) after changing how a scene looks.
# SCENES=mine,disco does only those.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
OUT=$work SIZE=960x540 AT=${AT:-9.2} flutter test --enable-impeller tool/render_scenes_test.dart
for png in "$work"/*.png; do
  # Drawn at twice the size and shrunk: smooth edges.
  magick "$png" -resize 480x270 -strip -quality 86 "assets/previews/$(basename "$png" .png).jpg"
done
du -sh assets/previews
