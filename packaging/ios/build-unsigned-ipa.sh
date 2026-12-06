#!/usr/bin/env bash
# Builds an unsigned IPA (iPhone app with the embedded Apple Watch app).
# Users sign it themselves (docs/INSTALL.md#ios-und-apple-watch).
#   packaging/ios/build-unsigned-ipa.sh <version> <build number> <output dir>
#
# `flutter build ipa` cannot be used: it passes `-sdk iphoneos`, which would
# also force the watchOS target onto the iOS SDK. Instead Flutter only writes
# its configuration and xcodebuild archives for a generic iOS device.
set -euo pipefail
VERSION="$1"; BUILD="$2"; OUT="$3"
ARCHIVE="$(mktemp -d)/Schulpult.xcarchive"
LOG="${RUNNER_TEMP:-/tmp}/xcodebuild-ios.log"

flutter build ios --release --config-only --no-codesign \
  --build-name="$VERSION" --build-number="$BUILD" --dart-define=UNITS_CHANNEL=github

(
  cd ios
  if [[ -f Podfile ]]; then pod install; fi
  set +e
  xcodebuild -workspace Runner.xcworkspace -scheme Runner -configuration Release \
    -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" archive \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
    > "$LOG" 2>&1
  status=$?
  set -e
  grep -E "error:|ARCHIVE (SUCCEEDED|FAILED)" "$LOG" || true
  if [[ $status -ne 0 ]]; then tail -n 150 "$LOG"; exit "$status"; fi
)

APP="$ARCHIVE/Products/Applications/Runner.app"
test -d "$APP/Watch/UnitsWatch.app" || { echo "::error::Watch app missing in $APP/Watch"; exit 1; }
STAGE="$(mktemp -d)"
mkdir -p "$STAGE/Payload" "$OUT"
cp -R "$APP" "$STAGE/Payload/"
(cd "$STAGE" && zip -qry "$OLDPWD/$OUT/Schulpult-$VERSION-ios-unsigned.ipa" Payload)
echo "IPA: $OUT/Schulpult-$VERSION-ios-unsigned.ipa"
