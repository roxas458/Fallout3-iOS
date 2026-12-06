#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/build/ios-probe/Fallout3Probe.app"
BIN="$APP/Fallout3Probe"
OUT="$ROOT/build/ios-validation"
mkdir -p "$OUT"
test -f "$BIN"
test "$(xcrun lipo -archs "$BIN")" = arm64
xcrun vtool -show-build "$BIN" | tee "$OUT/platform.txt"
grep -Eq 'platform[[:space:]]+IOS$' "$OUT/platform.txt"
xcrun otool -L "$BIN" | tee "$OUT/dependencies.txt"
grep -q UIKit.framework "$OUT/dependencies.txt"
grep -q CoreGraphics.framework "$OUT/dependencies.txt"
grep -q Metal.framework "$OUT/dependencies.txt"
grep -q AVFoundation.framework "$OUT/dependencies.txt"
grep -q GameController.framework "$OUT/dependencies.txt"
if grep -Eq 'AppKit.framework|/opt/homebrew/|/usr/local/|libunicorn|libmtld3d' "$OUT/dependencies.txt"; then
  echo "Unexpected desktop/external dependency" >&2
  exit 1
fi
plutil -lint "$APP/Info.plist"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Info.plist")" = 0.9.1
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
mkdir "$STAGE/Payload"
ditto "$APP" "$STAGE/Payload/Fallout3Probe.app"
# A linker-generated ad-hoc signature is not device provisioning. Remove it
# from the staged copy if present; the artifact is explicitly unsigned.
STAGED="$STAGE/Payload/Fallout3Probe.app/Fallout3Probe"
if codesign -dv "$STAGED" >/dev/null 2>&1; then
  codesign --remove-signature "$STAGED"
fi
rm -rf "$STAGE/Payload/Fallout3Probe.app/_CodeSignature"
IPA="$OUT/Fallout3Probe-0.9.1-unsigned.ipa"
rm -f "$IPA"
ditto -c -k --keepParent "$STAGE/Payload" "$IPA"
unzip -tq "$IPA"
unzip -Z1 "$IPA" | grep -Fx 'Payload/Fallout3Probe.app/Fallout3Probe'
unzip -Z1 "$IPA" | grep -Fx 'Payload/Fallout3Probe.app/Info.plist'
{
  echo 'Fallout 3 iOS 0.9.1 platform validation'
  echo 'Architecture: ARM64'
  echo 'Platform: iPhoneOS (not simulator)'
  echo 'Signing: unsigned; requires valid Apple provisioning'
  echo 'Game executed: NO'
  echo 'Device tested: NO'
  echo 'AOT game code and game resources: not bundled'
  git -C "$ROOT" rev-parse HEAD
  cat "$OUT/platform.txt" "$OUT/dependencies.txt"
} > "$OUT/validation.txt"
(cd "$OUT" && shasum -a 256 Fallout3Probe-0.9.1-unsigned.ipa > SHA256SUMS.txt)
echo "Unsigned validation archive: $IPA"
