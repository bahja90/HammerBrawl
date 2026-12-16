#!/usr/bin/env bash
set -euo pipefail

# Local-First Zero-Actions-Burn Release Pipeline for Hammer Brawl
# Runs tests, Release iOS archive, and (when ASC API key is present) direct TestFlight upload locally on your MacBook!

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT="$ROOT/HammerBrawl.xcodeproj"
SCHEME="HammerBrawl"
DATE_DIR="$(date +%Y-%m-%d)"

SHORT_VER=$(grep -m1 "MARKETING_VERSION =" "$PROJECT/project.pbxproj" | awk -F'= ' '{print $2}' | tr -d '; ')
BUILD_NUM=$(grep -m1 "CURRENT_PROJECT_VERSION =" "$PROJECT/project.pbxproj" | awk -F'= ' '{print $2}' | tr -d '; ')
ARCHIVE_PATH="$HOME/Library/Developer/Xcode/Archives/$DATE_DIR/HammerBrawl v${SHORT_VER} (Build ${BUILD_NUM}).xcarchive"

echo "=== [1/3] Running HammerBrawlCore Swift unit tests locally ==="
swift test --package-path "$ROOT" --disable-sandbox

echo "=== [2/3] Archiving Hammer Brawl v${SHORT_VER} (Build ${BUILD_NUM}) locally via Xcode ==="
mkdir -p "$(dirname "$ARCHIVE_PATH")"
rm -rf "$ARCHIVE_PATH"
xcodebuild -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE_PATH" \
  archive

echo "Verified archive version:"
/usr/libexec/PlistBuddy \
  -c "Print :ApplicationProperties:CFBundleShortVersionString" \
  -c "Print :ApplicationProperties:CFBundleVersion" \
  "$ARCHIVE_PATH/Info.plist"

echo "=== [3/3] Uploading to App Store Connect (Zero GitHub Actions Credits!) ==="
EXPORT_DIR="$ROOT/build/export_v${SHORT_VER}_b${BUILD_NUM}"
EXPORT_PLIST="$ROOT/build/ExportOptions.plist"
mkdir -p "$EXPORT_DIR"
cat > "$EXPORT_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>destination</key>
  <string>upload</string>
  <key>method</key>
  <string>app-store-connect</string>
  <key>signingStyle</key>
  <string>automatic</string>
  <key>teamID</key>
  <string>W95S79WDG5</string>
  <key>uploadSymbols</key>
  <true/>
</dict>
</plist>
PLIST

if [ -n "${ASC_KEY_ID:-}" ] && [ -n "${ASC_ISSUER_ID:-}" ] && [ -n "${ASC_KEY_PATH:-}" ] && [ -f "${ASC_KEY_PATH:-}" ]; then
  xcodebuild -exportArchive \
    -archivePath "$ARCHIVE_PATH" \
    -exportPath "$EXPORT_DIR" \
    -exportOptionsPlist "$EXPORT_PLIST" \
    -allowProvisioningUpdates \
    -authenticationKeyPath "$ASC_KEY_PATH" \
    -authenticationKeyID "$ASC_KEY_ID" \
    -authenticationKeyIssuerID "$ASC_ISSUER_ID"
else
  xcodebuild -exportArchive \
    -archivePath "$ARCHIVE_PATH" \
    -exportPath "$EXPORT_DIR" \
    -exportOptionsPlist "$EXPORT_PLIST" \
    -allowProvisioningUpdates
fi
rm -rf "$EXPORT_DIR"
echo "Uploaded Hammer Brawl v${SHORT_VER} (Build ${BUILD_NUM}) to App Store Connect!"
