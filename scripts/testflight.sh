#!/usr/bin/env bash
# Archive KitchenMate and upload it to TestFlight.
# Usage: ASC_ISSUER_ID=<issuer uuid> scripts/testflight.sh [--archive-only]
# Auth: App Store Connect API key. Defaults to the repo-root AuthKey_*.p8 (gitignored);
# override with ASC_KEY_PATH / ASC_KEY_ID.
set -euo pipefail
cd "$(dirname "$0")/.."

KEY_PATH="${ASC_KEY_PATH:-$(ls AuthKey_*.p8 2>/dev/null | head -1)}"
[[ -f "$KEY_PATH" ]] || { echo "No API key: set ASC_KEY_PATH or place AuthKey_<ID>.p8 in repo root" >&2; exit 1; }
KEY_PATH="$(cd "$(dirname "$KEY_PATH")" && pwd)/$(basename "$KEY_PATH")"
KEY_ID="${ASC_KEY_ID:-$(basename "$KEY_PATH" .p8 | sed 's/^AuthKey_//')}"
: "${ASC_ISSUER_ID:?Set ASC_ISSUER_ID (App Store Connect > Users and Access > Integrations)}"

AUTH=(-allowProvisioningUpdates
  -authenticationKeyPath "$KEY_PATH"
  -authenticationKeyID "$KEY_ID"
  -authenticationKeyIssuerID "$ASC_ISSUER_ID")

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
