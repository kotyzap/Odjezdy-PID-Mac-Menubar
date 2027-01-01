#!/bin/bash
# ./build.sh        builds Odjezdy-PID-<version>.zip in the folder above
# ./build.sh test   runs the tests; add a path to stops.json for the stop list checks
set -euo pipefail
cd "$(dirname "$0")"
VERSION=1.6
NAME="Odjezdy PID"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

if [ "${1:-}" = test ]; then
  swiftc -swift-version 5 Sources/Core.swift Tests/main.swift -o "$WORK/tests"
  "$WORK/tests" "${@:2}"
  exit
fi

PKG="$WORK/$NAME"
APP="$PKG/$NAME.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
for ARCH in arm64 x86_64; do
  swiftc -O -swift-version 5 -target $ARCH-apple-macos13.0 Sources/*.swift -o "$WORK/$ARCH"
done
lipo -create "$WORK/arm64" "$WORK/x86_64" -output "$APP/Contents/MacOS/OdjezdyPID"
swift icon.swift "$WORK/AppIcon.iconset"
iconutil -c icns "$WORK/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"
# The identifier is from the app's first name. Changing it would lose saved settings.
cat > "$APP/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundleIdentifier</key><string>dev.4xs.prague-departures</string>
  <key>CFBundleExecutable</key><string>OdjezdyPID</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>4xs.dev</string>
</dict></plist>
P
cp README.txt "$PKG/"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"
ZIP="$(cd .. && pwd)/Odjezdy-PID-$VERSION.zip"
rm -f "$ZIP"
ditto -c -k --norsrc --keepParent "$PKG" "$ZIP"
echo "$ZIP"
