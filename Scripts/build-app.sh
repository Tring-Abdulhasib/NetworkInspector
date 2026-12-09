#!/bin/zsh
# Builds a release NetworkInspector.app in ./build, signed ad hoc for this Mac.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --product NetworkInspector
BIN="$(swift build -c release --show-bin-path)/NetworkInspector"
APP="build/NetworkInspector.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/NetworkInspector"
[[ -f Assets/AppIcon.icns ]] || Scripts/build-icon.sh
cp Assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Network Inspector</string>
    <key>CFBundleDisplayName</key><string>Network Inspector</string>
    <key>CFBundleIdentifier</key><string>com.networkinspector.app</string>
    <key>CFBundleExecutable</key><string>NetworkInspector</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSHighResolutionCapable</key><true/>
    <!-- The proxy forwards plain-HTTP calls for the devices it serves, so ATS must not block them. -->
    <key>NSAppTransportSecurity</key>
    <dict><key>NSAllowsArbitraryLoads</key><true/></dict>
    <key>NSLocalNetworkUsageDescription</key>
    <string>Network Inspector receives traffic from iPhones and Apple TVs on your network.</string>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP"
echo "Built $APP"
