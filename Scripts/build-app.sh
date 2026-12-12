#!/bin/zsh
# Builds a release NetworkInspector.app in ./build, signed ad hoc for this Mac.
set -euo pipefail
cd "$(dirname "$0")/.."

xcodebuild \
    -project NetworkInspector.xcodeproj \
    -scheme NetworkInspector \
    -configuration Release \
    build

PRODUCTS_DIR="$(xcodebuild -project NetworkInspector.xcodeproj -scheme NetworkInspector -configuration Release -showBuildSettings | awk -F ' = ' '/^[[:space:]]*BUILT_PRODUCTS_DIR = / { print $2; exit }')"
mkdir -p build
rm -rf build/NetworkInspector.app
ditto "$PRODUCTS_DIR/NetworkInspector.app" build/NetworkInspector.app
echo "Built build/NetworkInspector.app"
