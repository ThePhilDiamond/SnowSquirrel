#!/bin/bash
# Builds "Snow Squirrel.app" into build/, ad-hoc signed, from a clean checkout.
# Needs macOS 14 or later and the Xcode Command Line Tools; Xcode itself is not required.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=$(cat VERSION)
grep -q "version = \"$VERSION\"" Sources/SnowSquirrelCore/CaseReport.swift || { echo "VERSION ($VERSION) and SnowSquirrel.version in CaseReport.swift differ"; exit 1; }
APP="build/Snow Squirrel.app"

swift build -c release --product SnowSquirrelApp
BIN=$(swift build -c release --show-bin-path)

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/SnowSquirrelApp" "$APP/Contents/MacOS/Snow Squirrel"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# the license, terms, and notices travel with the app (the MIT notice must be in every copy)
cp LICENSE TERMS.md THIRD_PARTY_NOTICES.md "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Snow Squirrel</string>
  <key>CFBundleDisplayName</key><string>Snow Squirrel</string>
  <key>CFBundleIdentifier</key><string>app.snowsquirrel.mac</string>
  <key>CFBundleExecutable</key><string>Snow Squirrel</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>Copyright © 2026 Philip Diamond. Open source under the GNU AGPL v3.0 only.</string>
</dict>
</plist>
PLIST
codesign --force --deep --sign - "$APP"
echo "Built $APP (version $VERSION)"
