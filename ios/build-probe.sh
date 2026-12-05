#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/build/ios-probe/Fallout3Probe.app"
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
mkdir -p "$APP"
xcrun --sdk iphoneos clang -target arm64-apple-ios16.0 -isysroot "$SDK" \
  -fobjc-arc -Wall -Wextra -Wno-unused-parameter \
  "$ROOT/ios/PlatformProbe.m" -framework UIKit -framework Metal -framework QuartzCore \
  -o "$APP/Fallout3Probe"
cp "$ROOT/ios/Info.plist" "$APP/Info.plist"
plutil -lint "$APP/Info.plist"
xcrun vtool -show-build "$APP/Fallout3Probe"
echo "Unsigned iOS probe: $APP"
