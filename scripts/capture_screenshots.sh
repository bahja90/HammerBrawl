#!/bin/bash
set -euo pipefail

ROOT="/Users/bahja/.gemini/antigravity/scratch/HammerBrawl"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
STUDIO="file://${ROOT}/scripts/screenshot_studio.html"
TMP_PROFILE="/tmp/hb-screenshot-chrome"

mkdir -p "${ROOT}/AppStoreScreenshots/iPhone" "${ROOT}/AppStoreScreenshots/iPad" "${TMP_PROFILE}"

NAMES=("01_title_menu" "02_war_room" "03_neon_battle" "04_atlantis_teams")

for idx in 1 2 3 4; do
  name="${NAMES[$((idx-1))]}"
  # iPhone 6.1"/6.3" Dynamic Island Landscape (exact Apple spec: 2622 x 1206)
  "${CHROME}" --headless=new --disable-gpu --user-data-dir="${TMP_PROFILE}" \
    --allow-file-access-from-files --force-device-scale-factor=2 \
    --window-size=1311,603 --virtual-time-budget=2500 \
    --screenshot="${ROOT}/AppStoreScreenshots/iPhone/${name}.png" \
    "${STUDIO}?shot=${idx}" 2>/dev/null

  # iPad 13" Landscape (exact Apple spec: 2752 x 2064)
  "${CHROME}" --headless=new --disable-gpu --user-data-dir="${TMP_PROFILE}" \
    --allow-file-access-from-files --force-device-scale-factor=2 \
    --window-size=1376,1032 --virtual-time-budget=2500 \
    --screenshot="${ROOT}/AppStoreScreenshots/iPad/${name}.png" \
    "${STUDIO}?shot=${idx}" 2>/dev/null

  # Guarantee exact opaque RGB PNG dimensions (no alpha channel surprises)
  sips -z 1206 2622 "${ROOT}/AppStoreScreenshots/iPhone/${name}.png" >/dev/null
  sips -z 2064 2752 "${ROOT}/AppStoreScreenshots/iPad/${name}.png" >/dev/null
done

rm -rf "${TMP_PROFILE}"
echo "Captured 4 iPhone (2622x1206) and 4 iPad (2752x2064) screenshots!"
ls -lh "${ROOT}/AppStoreScreenshots/iPhone" "${ROOT}/AppStoreScreenshots/iPad"
