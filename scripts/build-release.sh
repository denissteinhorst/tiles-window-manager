#!/usr/bin/env bash
# Builds an ad-hoc signed Release of TilesWM and packages it for distribution.
#
# The app is not signed with an Apple Developer ID and not notarized. The
# ad-hoc signature seals the whole bundle, so macOS shows the regular
# "Open Anyway" flow instead of reporting the app as damaged.
#
# Output (in build/release/), named after the app version like the release tag:
#   tiles-window-manager-v<version>.zip         app plus license files
#   tiles-window-manager-v<version>.zip.sha256  checksum of the ZIP
#
# Used locally and by .github/workflows/release.yml. On GitHub Actions the
# asset paths are also written to $GITHUB_OUTPUT.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT/build"
DERIVED="$BUILD_DIR/DerivedData"
OUT="$BUILD_DIR/release"
APP="$DERIVED/Build/Products/Release/TilesWM.app"

rm -rf "$DERIVED" "$OUT"
mkdir -p "$OUT"

xcodebuild \
  -project "$ROOT/TilesWM.xcodeproj" \
  -scheme tileswm \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -derivedDataPath "$DERIVED" \
  CODE_SIGN_STYLE=Manual \
  CODE_SIGN_IDENTITY=- \
  DEVELOPMENT_TEAM= \
  clean build \
  | grep -E "error:|warning: .*TilesWM/|BUILD (SUCCEEDED|FAILED)" || true

if [[ ! -d "$APP" ]]; then
  echo "Build failed: $APP not found" >&2
  exit 1
fi

# Seal the complete bundle (resources included) with an ad-hoc signature.
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Contents/Info.plist")"
ZIP="$OUT/tiles-window-manager-v$VERSION.zip"

# Package the app together with the license files required for distribution.
STAGE="$BUILD_DIR/stage"
rm -rf "$STAGE"
mkdir -p "$STAGE/TilesWM"
ditto "$APP" "$STAGE/TilesWM/TilesWM.app"
cp "$ROOT/LICENSE" "$ROOT/ADDITIONAL_TERMS" "$ROOT/THIRD_PARTY_NOTICES" "$STAGE/TilesWM/"
(cd "$STAGE" && ditto -c -k --sequesterRsrc --keepParent TilesWM "$ZIP")
rm -rf "$STAGE"
(cd "$OUT" && shasum -a 256 "$(basename "$ZIP")" > "$(basename "$ZIP").sha256")

if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  {
    echo "version=$VERSION"
    echo "zip=$ZIP"
    echo "sha256=$ZIP.sha256"
  } >> "$GITHUB_OUTPUT"
fi

echo
echo "TilesWM $VERSION ($BUILD), ad-hoc signed"
echo "ZIP:    $ZIP"
echo "SHA256: $(cut -d' ' -f1 "$ZIP.sha256")"
