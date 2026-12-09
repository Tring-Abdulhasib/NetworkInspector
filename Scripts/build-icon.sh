#!/bin/zsh
# Renders the app icon at every macOS size from Scripts/make-icon.swift and packs Assets/AppIcon.icns.
# Run it again after changing the drawing; build-app.sh copies the result into the app.
set -euo pipefail
cd "$(dirname "$0")/.."

ICONSET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONSET" Assets
swiftc -O Scripts/make-icon.swift -o "$ICONSET/../make-icon"
for size in 16 32 128 256 512; do
    "$ICONSET/../make-icon" "$ICONSET/icon_${size}x${size}.png" $size > /dev/null
    "$ICONSET/../make-icon" "$ICONSET/icon_${size}x${size}@2x.png" $((size * 2)) > /dev/null
done
"$ICONSET/../make-icon" Assets/AppIcon.png 1024 > /dev/null
iconutil -c icns "$ICONSET" -o Assets/AppIcon.icns
echo "Built Assets/AppIcon.icns"
