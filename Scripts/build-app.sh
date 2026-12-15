#!/bin/zsh
# Builds a release Pigeon.app in ./build, signed ad hoc for this Mac.
set -euo pipefail
cd "$(dirname "$0")/.."

xcodebuild \
    -project NetworkInspector.xcodeproj \
    -scheme NetworkInspector \
    -configuration Release \
    build

PRODUCTS_DIR="$(xcodebuild -project NetworkInspector.xcodeproj -scheme NetworkInspector -configuration Release -showBuildSettings | awk -F ' = ' '/^[[:space:]]*BUILT_PRODUCTS_DIR = / { print $2; exit }')"
mkdir -p build
rm -rf build/Pigeon.app build/NetworkInspector.app
ditto "$PRODUCTS_DIR/Pigeon.app" build/Pigeon.app
echo "Built build/Pigeon.app"
