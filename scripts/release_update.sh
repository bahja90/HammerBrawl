#!/usr/bin/env bash
set -euo pipefail

# Hammer Brawl Automated Release, Archive & Auto-Distribute Pipeline
# Runs automatically after every 0.xx update:
#   1. Unit tests (swift test)
#   2. Signed iOS Release .xcarchive directly into Xcode Organizer's Archives directory
#   3. Automatic Distribution / Upload to App Store Connect:
#      - Mode A (Recommended, zero-click cloud signing): App Store Connect API Key (.p8)
#      - Mode B (App-Specific Password): local IPA export + xcrun altool --upload-app
#      - Fallback: opens the ready archive in Xcode Organizer for 1-click Distribute
#   4. Parallel website production build + Vercel deploy (hammer-brawl.vercel.app)
#   5. Fresh iPhone (2622x1206) & iPad (2752x2064) App Store screenshots
#
# Configure once in ~/.hammerbrawl-release.env (chmod 600):
#   # Mode A (App Store Connect API Key - best, works with Apple cloud signing):
#   ASC_KEY_PATH="$HOME/.appstoreconnect/private_keys/AuthKey_XXXXXXXXXX.p8"
#   ASC_KEY_ID="XXXXXXXXXX"
#   ASC_ISSUER_ID="xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
#
#   # OR Mode B (App-Specific Password + local Apple Distribution cert):
#   APPLE_ID="mohamedtag13@gmail.com"
#   ASC_APP_SPECIFIC_PASSWORD="xxxx-xxxx-xxxx-xxxx"

ROOT_DIR="/Users/bahja/.gemini/antigravity/scratch/HammerBrawl"
PBXPROJ="$ROOT_DIR/HammerBrawl.xcodeproj/project.pbxproj"

if [[ -f "$HOME/.hammerbrawl-release.env" ]]; then
  # shellcheck disable=SC1090
  source "$HOME/.hammerbrawl-release.env"
fi

VERSION=$(grep -m1 "MARKETING_VERSION = " "$PBXPROJ" | sed -E 's/.*= ([^;]+);/\1/')
BUILD=$(grep -m1 "CURRENT_PROJECT_VERSION = " "$PBXPROJ" | sed -E 's/.*= ([^;]+);/\1/')
DATE_DIR=$(date +%Y-%m-%d)
TIMESTAMP=$(date +%H-%M-%S)
XCODE_ARCHIVES_DIR="$HOME/Library/Developer/Xcode/Archives/$DATE_DIR"
ARCHIVE_PATH="$XCODE_ARCHIVES_DIR/HammerBrawl v${VERSION} (Build ${BUILD}) ${TIMESTAMP}.xcarchive"

echo "=== [1/5] Running Hammer Brawl Core unit tests (v${VERSION} Build ${BUILD}) ==="
swift test --package-path "$ROOT_DIR" --disable-sandbox

echo "=== [2/5] Archiving signed Release iOS build into Xcode Organizer ==="
mkdir -p "$XCODE_ARCHIVES_DIR"
xcodebuild \
  -project "$ROOT_DIR/HammerBrawl.xcodeproj" \
  -scheme HammerBrawl \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "$ARCHIVE_PATH" \
  -allowProvisioningUpdates \
  archive

echo "✓ Archive ready in Xcode Organizer: $ARCHIVE_PATH"

echo "=== [3/5] Auto-Distributing to App Store Connect ==="
EXPORT_PLIST="/tmp/HammerBrawl-ExportOptions.plist"
EXPORT_DIR="/tmp/HammerBrawl-Export"
rm -rf "$EXPORT_DIR"

if [[ -n "${ASC_KEY_PATH:-}" && -n "${ASC_KEY_ID:-}" && -n "${ASC_ISSUER_ID:-}" ]]; then
  cat > "$EXPORT_PLIST" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>destination</key><string>upload</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
  <key>method</key><string>app-store-connect</string>
  <key>signingStyle</key><string>automatic</string>
  <key>teamID</key><string>W95S79WDG5</string>
  <key>uploadSymbols</key><true/>
</dict>
</plist>
PLIST
  xcodebuild -exportArchive \
    -archivePath "$ARCHIVE_PATH" \
    -exportOptionsPlist "$EXPORT_PLIST" \
    -exportPath "$EXPORT_DIR" \
    -authenticationKeyPath "$ASC_KEY_PATH" \
    -authenticationKeyID "$ASC_KEY_ID" \
    -authenticationKeyIssuerID "$ASC_ISSUER_ID" \
    -allowProvisioningUpdates
  echo "✓ Uploaded v${VERSION} (Build ${BUILD}) to App Store Connect via API Key!"

elif [[ -n "${APPLE_ID:-}" && -n "${ASC_APP_SPECIFIC_PASSWORD:-}" ]]; then
  cat > "$EXPORT_PLIST" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>destination</key><string>export</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
  <key>method</key><string>app-store-connect</string>
  <key>signingStyle</key><string>automatic</string>
  <key>teamID</key><string>W95S79WDG5</string>
  <key>uploadSymbols</key><true/>
</dict>
</plist>
PLIST
  xcodebuild -exportArchive \
    -archivePath "$ARCHIVE_PATH" \
    -exportOptionsPlist "$EXPORT_PLIST" \
    -exportPath "$EXPORT_DIR" \
    -allowProvisioningUpdates
  IPA_PATH=$(find "$EXPORT_DIR" -name "*.ipa" -print -quit)
  xcrun altool --upload-app --type ios -f "$IPA_PATH" -u "$APPLE_ID" -p "$ASC_APP_SPECIFIC_PASSWORD"
  echo "✓ Uploaded v${VERSION} (Build ${BUILD}) to App Store Connect via altool!"

else
  echo "⚠ Auto-upload credentials not configured yet in ~/.hammerbrawl-release.env."
  echo "  Opening archive in Xcode Organizer for 1-click Distribute App..."
  open "$ARCHIVE_PATH"
fi

echo "=== [4/5] Updating & deploying live Vercel website (hammer-brawl.vercel.app) ==="
export PATH="/Users/bahja/.nvm/versions/node/$(ls "$HOME/.nvm/versions/node" 2>/dev/null | tail -1)/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
npm --prefix "$ROOT_DIR/website" run build
if command -v vercel >/dev/null 2>&1; then
  vercel deploy --prod --yes --cwd "$ROOT_DIR/website"
fi

echo "=== [5/5] Regenerating App Store screenshots (iPhone + iPad) ==="
bash "$ROOT_DIR/scripts/capture_screenshots.sh"

echo ""
echo "🎉 Hammer Brawl v${VERSION} (Build ${BUILD}) pipeline complete!"
echo "   Archive: $ARCHIVE_PATH"
