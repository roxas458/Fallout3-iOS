#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/build/ios-probe/Fallout3Probe.app"
OBJ="$ROOT/build/ios-probe/obj"
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
R="$ROOT/upstream/recomp"
mkdir -p "$APP" "$OBJ"
FLAGS=(-target arm64-apple-ios16.0 -isysroot "$SDK" -O2 -Wall -Wextra -Wno-unused-parameter -DFNV_GAME_FALLOUT3 -I"$R" -I"$R/host" -I"$ROOT/macos")
# Deliberately omit RT_FIXED_MEM, RT_NO_TSO and Unicorn fallback.
xcrun --sdk iphoneos clang "${FLAGS[@]}" -std=gnu11 -c "$ROOT/ios/RuntimeProbe.c" -o "$OBJ/runtime.o"
xcrun --sdk iphoneos clang "${FLAGS[@]}" -std=gnu11 -c "$R/rt_dispatch.c" -o "$OBJ/dispatch.o"
xcrun --sdk iphoneos clang "${FLAGS[@]}" -std=gnu11 -c "$R/host/gheap.c" -o "$OBJ/heap.o"
xcrun --sdk iphoneos clang "${FLAGS[@]}" -std=gnu11 -fno-fast-math -c "$R/host/sm2msl.c" -o "$OBJ/shaders.o"
xcrun --sdk iphoneos clang "${FLAGS[@]}" -fobjc-arc -c "$ROOT/ios/GraphicsProbe.m" -o "$OBJ/graphics.o"
xcrun --sdk iphoneos clang "${FLAGS[@]}" -fobjc-arc -c "$ROOT/ios/GameData.m" -o "$OBJ/gamedata.o"
xcrun --sdk iphoneos clang "${FLAGS[@]}" -std=gnu11 -c "$ROOT/macos/FNVAudioMixer.c" -o "$OBJ/mixer.o"
xcrun --sdk iphoneos clang "${FLAGS[@]}" -fobjc-arc -c "$ROOT/ios/MediaProbe.m" -o "$OBJ/media.o"
xcrun --sdk iphoneos clang "${FLAGS[@]}" -std=gnu11 -c "$R/host/input.c" -o "$OBJ/input.o"
xcrun --sdk iphoneos clang "${FLAGS[@]}" -std=gnu11 -c "$ROOT/macos/FNVPad.c" -o "$OBJ/pad.o"
xcrun --sdk iphoneos clang "${FLAGS[@]}" -std=gnu11 -c "$ROOT/ios/TouchInput.c" -o "$OBJ/touch.o"
xcrun --sdk iphoneos clang "${FLAGS[@]}" -fobjc-arc -c "$ROOT/ios/TouchController.m" -o "$OBJ/controls.o"
xcrun --sdk iphoneos clang "${FLAGS[@]}" -fobjc-arc -c "$ROOT/ios/PlatformProbe.m" -o "$OBJ/platform.o"
xcrun --sdk iphoneos clang "${FLAGS[@]}" "$OBJ/platform.o" "$OBJ/runtime.o" "$OBJ/dispatch.o" "$OBJ/heap.o" "$OBJ/graphics.o" "$OBJ/shaders.o" "$OBJ/gamedata.o" "$OBJ/mixer.o" "$OBJ/media.o" "$OBJ/input.o" "$OBJ/pad.o" "$OBJ/touch.o" "$OBJ/controls.o" \
  -framework UIKit -framework Metal -framework QuartzCore -framework Foundation -framework UniformTypeIdentifiers -framework AVFoundation -framework AVKit -framework GameController -o "$APP/Fallout3Probe"
cp "$ROOT/ios/Info.plist" "$APP/Info.plist"
plutil -lint "$APP/Info.plist"
xcrun vtool -show-build "$APP/Fallout3Probe"
echo "Unsigned iOS probe: $APP"
