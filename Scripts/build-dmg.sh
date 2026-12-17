#!/bin/zsh
# Builds a universal (Apple silicon and Intel) release Pigeon.app and packs it into build/Pigeon-<version>.dmg,
# with an Applications shortcut and install notes. The app is signed ad hoc: without a Developer ID
# certificate it can't be notarized, so the first launch needs "Open Anyway" (see the notes in the DMG).
set -euo pipefail
cd "$(dirname "$0")/.."

DERIVED=build/DerivedData-dmg
xcodebuild \
    -project NetworkInspector.xcodeproj \
    -scheme NetworkInspector \
    -configuration Release \
    -destination 'generic/platform=macOS' \
    -derivedDataPath "$DERIVED" \
    ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
    build -quiet

APP="$DERIVED/Build/Products/Release/Pigeon.app"
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")
codesign --force --deep --sign - "$APP"

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/Pigeon.app"
ln -s /Applications "$STAGE/Applications"
cat > "$STAGE/Read Me First.txt" <<NOTES
Pigeon $VERSION

1. Drag Pigeon onto Applications.
2. Open Pigeon. macOS says it can't check it for malicious software, because the app
   isn't notarized by Apple. Click Done (not Move to Bin).
3. Open System Settings > Privacy & Security, scroll down, and click Open Anyway next to
   "Pigeon was blocked". Confirm with your password. You only do this once.

Or, in Terminal, after copying it to Applications:
   xattr -dr com.apple.quarantine /Applications/Pigeon.app

Pigeon needs macOS 14 or later. Open Setup in the app to connect this Mac, simulators,
iPhones and Apple TVs.
NOTES

mkdir -p build
DMG="build/Pigeon-$VERSION.dmg"
rm -f "$DMG"
hdiutil create -volname "Pigeon $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" -quiet
echo "Built $DMG ($(lipo -archs "$APP/Contents/MacOS/Pigeon"))"
