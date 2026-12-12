#!/bin/zsh
# Renders the app icon at every macOS size from Scripts/make-icon.swift into the Asset Catalog.
# Run it again after changing the drawing.
set -euo pipefail
cd "$(dirname "$0")/.."

APPICONSET="NetworkInspector/Assets.xcassets/AppIcon.appiconset"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$APPICONSET"
swiftc -O Scripts/make-icon.swift -o "$TMP/make-icon"
for size in 16 32 128 256 512; do
    "$TMP/make-icon" "$APPICONSET/icon_${size}x${size}.png" $size > /dev/null
    "$TMP/make-icon" "$APPICONSET/icon_${size}x${size}@2x.png" $((size * 2)) > /dev/null
done
echo "Built $APPICONSET"
