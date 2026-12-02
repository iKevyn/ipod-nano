#!/bin/zsh
# Builds "iPod Nano.app" into ./build (add --install to copy it into /Applications)
set -e
cd "$(dirname "$0")"
ROOT=$PWD
(cd app && swift build -c release)
APP="$ROOT/build/iPod Nano.app"
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp app/.build/release/Nano "$APP/Contents/MacOS/Nano"
if [ ! -f build/AppIcon.icns ]; then
  swift tools/icon.swift build/AppIcon.iconset && iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>iPod Nano</string>
  <key>CFBundleDisplayName</key><string>iPod Nano</string>
  <key>CFBundleIdentifier</key><string>dev.kevyn.nano</string>
  <key>CFBundleExecutable</key><string>Nano</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>NSAppleEventsUsageDescription</key><string>Pra colocar as músicas na playlist Nano do app Música e ver o que toca no Spotify.</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PL
SIGN="$(mktemp -d)/iPod Nano.app"
ditto --norsrc --noextattr --noacl "$APP" "$SIGN"
xattr -cr "$SIGN"
# Signing: uses a local self-signed identity if present (set SIGN_IDENTITY, default "Kevyn Dev"),
# which keeps macOS privacy permissions across rebuilds. Falls back to ad-hoc signing.
SIGN_ID="${SIGN_IDENTITY:-Kevyn Dev}"
if security find-identity -p codesigning 2>/dev/null | grep -q "$SIGN_ID"; then
  codesign --force --deep -s "$SIGN_ID" "$SIGN"
else
  codesign --force --deep -s - -r='designated => identifier "dev.kevyn.nano"' "$SIGN"
fi
rm -rf "$APP"; ditto "$SIGN" "$APP"

# Optional: ./build.sh --install copies the app into /Applications (quits the running copy first)
if [[ "$1" == "--install" ]]; then
  pkill -x Nano 2>/dev/null || true
  sleep 0.5
  rm -rf "/Applications/iPod Nano.app"
  cp -R "$SIGN" "/Applications/iPod Nano.app"
  echo "installed: /Applications/iPod Nano.app"
else
  echo "built: $APP"
  echo "run ./build.sh --install to copy it into /Applications"
fi
