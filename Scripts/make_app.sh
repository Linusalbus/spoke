#!/bin/bash
# Builds Spoke.app into ./build and (optionally) installs it to ~/Applications:  Scripts/make_app.sh [--install]
set -e
cd "$(dirname "$0")/.."
swift build -c release
APP="build/Spoke.app"
rm -rf "$APP" && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Spoke "$APP/Contents/MacOS/Spoke"
cp -R packs "$APP/Contents/Resources/packs"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<'PL'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Spoke</string>
<key>CFBundleDisplayName</key><string>Spoke</string>
<key>CFBundleIdentifier</key><string>app.spoke.Spoke</string>
<key>CFBundleExecutable</key><string>Spoke</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>VERSION_PLACEHOLDER</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>NSHighResolutionCapable</key><true/>
<key>CFBundleDocumentTypes</key><array><dict>
  <key>CFBundleTypeName</key><string>Spoke wheel</string>
  <key>CFBundleTypeRole</key><string>Editor</string>
  <key>LSHandlerRank</key><string>Owner</string>
  <key>LSItemContentTypes</key><array><string>app.spoke.wheel</string></array>
</dict></array>
<key>UTExportedTypeDeclarations</key><array><dict>
  <key>UTTypeIdentifier</key><string>app.spoke.wheel</string>
  <key>UTTypeDescription</key><string>Spoke wheel</string>
  <key>UTTypeConformsTo</key><array><string>public.data</string><string>public.archive</string></array>
  <key>UTTypeTagSpecification</key><dict><key>public.filename-extension</key><array><string>spoke</string></array></dict>
</dict></array>
<key>NSAppleEventsUsageDescription</key><string>Spoke runs the AppleScript buttons you add to your wheels.</string>
</dict></plist>
PL
sed -i '' "s/VERSION_PLACEHOLDER/$(cat VERSION)/" "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
echo "Built $APP"
if [ "$1" = "--install" ]; then
  mkdir -p ~/Applications && rm -rf ~/Applications/Spoke.app && cp -R "$APP" ~/Applications/
  # A stable identity keeps macOS permissions (Accessibility, Input Monitoring) across rebuilds. Set SPOKE_SIGN_ID to a
  # codesigning identity name from `security find-identity -p codesigning`; otherwise the ad-hoc signature stays.
  if [ -n "$SPOKE_SIGN_ID" ]; then codesign --force --sign "$SPOKE_SIGN_ID" ~/Applications/Spoke.app && echo "Signed with $SPOKE_SIGN_ID"; fi
  echo "Installed to ~/Applications/Spoke.app"
fi
