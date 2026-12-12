#!/usr/bin/env bash
# Archive KitchenMate and upload it to TestFlight.
# Usage: scripts/testflight.sh [--archive-only]
# Auth: uses the Apple ID signed in to Xcode (Settings > Accounts) by default.
# To use an App Store Connect API key instead, set ASC_ISSUER_ID and ASC_KEY_PATH
# (ASC_KEY_ID defaults to the key filename's AuthKey_<ID>.p8).
set -euo pipefail
cd "$(dirname "$0")/.."

AUTH=(-allowProvisioningUpdates)
if [[ -n "${ASC_ISSUER_ID:-}" ]]; then
  : "${ASC_KEY_PATH:?Set ASC_KEY_PATH to the AuthKey_<ID>.p8 file when using ASC_ISSUER_ID}"
  [[ -f "$ASC_KEY_PATH" ]] || { echo "No such key: $ASC_KEY_PATH" >&2; exit 1; }
  KEY_PATH="$(cd "$(dirname "$ASC_KEY_PATH")" && pwd)/$(basename "$ASC_KEY_PATH")"
  KEY_ID="${ASC_KEY_ID:-$(basename "$KEY_PATH" .p8 | sed 's/^AuthKey_//')}"
  AUTH+=(-authenticationKeyPath "$KEY_PATH"
    -authenticationKeyID "$KEY_ID"
    -authenticationKeyIssuerID "$ASC_ISSUER_ID")
fi

BUILD_NUMBER="${BUILD_NUMBER:-$(date +%Y%m%d%H%M)}"
ARCHIVE=build/KitchenMate.xcarchive

xcodegen generate
rm -rf "$ARCHIVE"
xcodebuild archive \
  -project KitchenMate.xcodeproj -scheme KitchenMate \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE" \
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
  "${AUTH[@]}"

[[ "${1:-}" == "--archive-only" ]] && { echo "Archived: $ARCHIVE"; exit 0; }

xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportOptionsPlist scripts/ExportOptions.plist \
  -exportPath build/export \
  "${AUTH[@]}"
echo "Uploaded build $BUILD_NUMBER to App Store Connect."
