#!/usr/bin/env bash
# Builds an unsigned IPA (iPhone app with the embedded Apple Watch app).
# Users sign it themselves (docs/INSTALL.md#ios-und-apple-watch).
#   packaging/ios/build-unsigned-ipa.sh <version> <build number> <output dir>
set -euo pipefail
VERSION="$1"; BUILD="$2"; OUT="$3"
ARCHIVE="$(mktemp -d)/Schulpult.xcarchive"
LOG="${RUNNER_TEMP:-/tmp}/xcodebuild-ios.log"

(
  cd apps/ios-native
  if ! command -v xcodegen >/dev/null; then
    brew install xcodegen
  fi
  xcodegen generate
  set +e
  xcodebuild -project SchulpultNative.xcodeproj -scheme SchulpultPhone \
    -configuration Release -destination 'generic/platform=iOS' \
    -archivePath "$ARCHIVE" archive \
    MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD" \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
    > "$LOG" 2>&1
  status=$?
  set -e
  grep -E "error:|ARCHIVE (SUCCEEDED|FAILED)" "$LOG" || true
  if [[ $status -ne 0 ]]; then tail -n 150 "$LOG"; exit "$status"; fi
)

APP="$ARCHIVE/Products/Applications/SchulpultPhone.app"
test -d "$APP" || { echo "::error::iOS app missing at $APP"; exit 1; }
if [[ ! -d "$APP/Watch/SchulpultWatch.app" && ! -d "$APP/PlugIns/SchulpultWatch.app" ]]; then
  echo "::error::Watch app missing in $APP/Watch or $APP/PlugIns"
  ls -la "$APP" || true
  exit 1
fi
STAGE="$(mktemp -d)"
mkdir -p "$STAGE/Payload" "$OUT"
cp -R "$APP" "$STAGE/Payload/"
IPA="Schulpult-$VERSION-ios-unsigned.ipa"
(cd "$STAGE" && zip -qry "$IPA" Payload)
# Shipped as a ZIP: the IPA plus a step-by-step guide for self-signing.
sed "s/VERSION/$VERSION/g" packaging/ios/ANLEITUNG.txt > "$STAGE/ANLEITUNG.txt"
(cd "$STAGE" && zip -qX "$OLDPWD/$OUT/Schulpult-$VERSION-ios.zip" "$IPA" ANLEITUNG.txt)
rm -rf "$STAGE"
echo "ZIP: $OUT/Schulpult-$VERSION-ios.zip"
