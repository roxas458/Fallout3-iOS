#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
R="$ROOT/upstream/recomp"; H="$R/host"; M="$ROOT/macos"
PLATFORM=iphoneos
TARGET=arm64-apple-ios16.0
CLI=0
PRIVATE=0
LINK_TEST=0
EXTRA=(-DFO3_PUBLIC_HOST_FIXTURE)
if [[ $# -eq 0 ]]; then
    OUT="$ROOT/build/ios-native-host"
elif [[ $# -eq 1 && "$1" == "--host-test" ]]; then
    CLI=1; PLATFORM=macosx; TARGET=arm64-apple-macos14.0
    OUT="$ROOT/build/native-host-test"
elif [[ $# -eq 2 && "$1" == "--aot-link-test" ]]; then
    PRIVATE=1; LINK_TEST=1
    OUT="$2"
    python3 - "$ROOT" "$OUT" <<'PY'
import pathlib,sys
root,out=map(lambda x:pathlib.Path(x).resolve(),sys.argv[1:])
if out==root or root in out.parents or out.exists():raise SystemExit("Synthetic AOT output must be new and outside repo")
out.mkdir(parents=True,mode=0o700)
(out/"AOTIdentity.h").write_text('#define FO3_AOT_SHA256 "'+'0'*64+'"\n#define FO3_AOT_ENTRY 4198400u\n')
PY
    EXTRA=(-DFO3_PRIVATE_AOT -DFO3_AOT_LINK_TEST -I"$OUT")
elif [[ $# -eq 4 && "$1" == "--private-aot" && "$3" == "--out" ]]; then
    umask 077
    PRIVATE=1
    AOT="$(cd "$2" && pwd)"; OUT="$4"
    python3 - "$ROOT" "$AOT" "$OUT" <<'PY'
import hashlib,json,pathlib,re,sys
root,aot,out=map(lambda x:pathlib.Path(x).resolve(),sys.argv[1:])
if out==root or root in out.parents or aot==root or root in aot.parents:
    raise SystemExit("Private AOT and output must be outside repository")
if out.exists():raise SystemExit("Private output must be new")
info=json.loads((aot/"AOTIdentity.json").read_text())
known={"df9f0e1ec2c5413a9cef2db2dde6d926b99707d528049af4eb15538587d55f99",
       "c3f97c2255fa041a851c17cf372d69aaadd8694e2dc4230ba556001bbfbd2f3e"}
digest=info["exe_sha256"];entry=info["entry"]
if digest not in known or not isinstance(entry,int) or not 0x10000<=entry<0x40000000:raise SystemExit("Unexpected AOT identity")
h=hashlib.sha256()
with (aot/"libFallout3AOT.a").open("rb") as stream:
    for block in iter(lambda:stream.read(1<<20),b""):h.update(block)
if h.hexdigest()!=info["archive_sha256"]:raise SystemExit("AOT archive hash mismatch")
out.mkdir(parents=True)
(out/"AOTIdentity.h").write_text('#define FO3_AOT_SHA256 "'+digest+'"\n#define FO3_AOT_ENTRY '+str(entry)+'u\n')
PY
    EXTRA=(-DFO3_PRIVATE_AOT -I"$OUT")
else
    echo "Usage: $0 [--host-test | --aot-link-test /new/tmp | --private-aot /private/aot --out /private/new-output]" >&2
    exit 2
fi
SDK="$(xcrun --sdk "$PLATFORM" --show-sdk-path)"
APP="$OUT/Fallout3NativeHost.app"; OBJ="$OUT/obj"; mkdir -p "$APP" "$OBJ"
FLAGS=(-target "$TARGET" -isysroot "$SDK" -O2 -Wall -Wno-unused-parameter -DFNV_GAME_FALLOUT3 -DFO3_IOS_NATIVE_HOST -DFO3_IOS_COMPACT_DISPATCH -I"$R" -I"$H" -I"$M" -I"$ROOT/ios")
objects=()
if [[ -n "${FO3_CODEC_PREFIX:-}" ]]; then
    CODEC_PLATFORM=ios
    if [[ $CLI -eq 1 ]]; then CODEC_PLATFORM=macos; fi
    CODEC="$(python3 - "$ROOT" "$FO3_CODEC_PREFIX" "$CODEC_PLATFORM" <<'PY'
import sys,json
from pathlib import Path
sys.path.insert(0,str(Path(sys.argv[1])/"tools"))
from native_codecs import validate
p=validate(sys.argv[2],sys.argv[3])
m=json.loads((p/"codec-manifest.json").read_text())
if sys.argv[3]=="ios" and m.get("deployment_target")!="16.0":
    raise ValueError("Build codecs specifically for iOS 16.0")
print(p)
PY
)"
    EXTRA+=(-DFNV_HAVE_VORBIS -I"$CODEC/include")
fi
failed=0
compile() {
    local src="$1" obj="$OBJ/$(basename "$1").o"
    shift
    echo "Compile ${src#"$ROOT/"}"
    if xcrun --sdk "$PLATFORM" clang "${FLAGS[@]}" "${EXTRA[@]}" "$@" -c "$src" -o "$obj"; then
        objects+=("$obj")
    else
        echo "Compilation failed: $src" >&2
        failed=$((failed+1))
    fi
}
# Actual MacBeth production host and Win32 tables, not RuntimeProbe.c.
# Exclude JIT fallback, desktop mtld3d dynamic backend, null renderer and Skyrim XAudio2.
for name in host gheap com d3d9 d3dx9 dinput dsound guest_diagnostics input media media_vorbis mmio scene_camera script_bridge script_ext shims_files shims_kernel32 shims_steam shims_sync shims_text shims_win shims_wsock shims_xlive sm2msl; do
    compile "$H/$name.c" -std=gnu11
done
compile "$R/rt_dispatch.c" -std=gnu11
compile "$M/FNVDisplay.c" -std=gnu11
compile "$M/FNVPad.c" -std=gnu11
compile "$M/FNVAudioMixer.c" -std=gnu11
compile "$M/FNVNativeMedia.m" -fobjc-arc
compile "$M/FNVNativeVideo.m" -fobjc-arc
compile "$H/dshow.m" -fobjc-arc
compile "$H/d3d9_metal.m" -fobjc-arc
compile "$ROOT/ios/NativeSurface.m" -fobjc-arc
compile "$ROOT/ios/PEImage.c" -std=gnu11
compile "$ROOT/ios/BootAudit.c" -std=gnu11
compile "$ROOT/ios/BCDecode.c" -std=c11
compile "$ROOT/ios/RenderTelemetry.c" -std=c11
compile "$ROOT/ios/PerformancePolicy.c" -std=c11
compile "$ROOT/ios/CrashJournal.c" -std=gnu11
compile "$ROOT/ios/AudioTelemetry.c" -std=c11
compile "$ROOT/ios/TouchInput.c" -std=gnu11
if [[ $CLI -eq 0 ]]; then
    compile "$ROOT/ios/GameData.m" -fobjc-arc
    compile "$ROOT/ios/GameEnvironment.m" -fobjc-arc
fi
if [[ $CLI -eq 1 ]]; then
    compile "$ROOT/ios/NativeHostCLI.c" -std=gnu11
else
    compile "$ROOT/ios/NativeHostApp.m" -fobjc-arc
    compile "$ROOT/ios/NativePerformance.m" -fobjc-arc
    compile "$ROOT/ios/TouchController.m" -fobjc-arc
    compile "$ROOT/ios/GameplayOverlay.m" -fobjc-arc
fi
if [[ $LINK_TEST -eq 1 ]]; then
    xcrun --sdk iphoneos clang "${FLAGS[@]}" -std=gnu11 -c "$ROOT/ios/AOTLinkFixtureEntry.c" -o "$OBJ/aot-entry.o"
    xcrun --sdk iphoneos clang "${FLAGS[@]}" -std=gnu11 -c "$ROOT/ios/AOTLinkFixtureTable.c" -o "$OBJ/aot-table.o"
    xcrun --sdk iphoneos libtool -static -o "$OUT/libSyntheticAOT.a" "$OBJ/aot-entry.o" "$OBJ/aot-table.o"
    objects+=("$OUT/libSyntheticAOT.a")
elif [[ $PRIVATE -eq 1 ]]; then
    test "$(xcrun lipo -archs "$AOT/libFallout3AOT.a")" = arm64
    objects+=("$AOT/libFallout3AOT.a")
else
    compile "$ROOT/ios/HostFixture.c" -std=gnu11
    compile "$ROOT/ios/RenderFixture.c" -std=gnu11
    compile "$ROOT/ios/InputFixture.c" -std=gnu11
    compile "$ROOT/ios/AudioFixture.c" -std=gnu11
fi
if [[ -n "${FO3_CODEC_PREFIX:-}" ]]; then
    objects+=("$CODEC/lib/libvorbisfile.a" "$CODEC/lib/libvorbis.a" "$CODEC/lib/libogg.a")
    mkdir -p "$APP/Licenses"; cp "$CODEC/licenses/ogg-COPYING" "$CODEC/licenses/vorbis-COPYING" "$APP/Licenses/"
fi
if [[ $failed -ne 0 ]]; then
    echo "$failed source file(s) failed; skipping link" >&2
    exit 1
fi
if [[ $CLI -eq 1 ]]; then
    xcrun --sdk "$PLATFORM" clang "${FLAGS[@]}" "${objects[@]}" \
      -framework CoreGraphics -framework Foundation -framework QuartzCore \
      -framework Metal -framework MetalFX -framework ImageIO -framework UniformTypeIdentifiers \
      -framework AVFoundation -framework AVKit -framework AudioToolbox -framework CoreMedia -framework CoreVideo \
      -o "$OUT/fo3-host-test"
    "$OUT/fo3-host-test"
    "$OUT/fo3-host-test" --trap-test
    xcrun --sdk macosx clang -target arm64-apple-macos14.0 -isysroot "$SDK" -fobjc-arc -framework Foundation "$ROOT/ios/GameEnvironment.m" "$ROOT/ios/GameEnvironmentTest.m" -o "$OUT/fo3-environment-test"
    "$OUT/fo3-environment-test"
    if [[ -n "${FO3_CODEC_PREFIX:-}" ]]; then
        xcrun --sdk macosx clang -target arm64-apple-macos14.0 -isysroot "$SDK" -I"$CODEC/include" "$ROOT/ios/VorbisFixture.c" "$CODEC/lib/libvorbisenc.a" "$CODEC/lib/libvorbisfile.a" "$CODEC/lib/libvorbis.a" "$CODEC/lib/libogg.a" -o "$OUT/fo3-vorbis-test"
        "$OUT/fo3-vorbis-test"
    fi
    exit 0
fi
echo "Link native iOS host"
xcrun --sdk "$PLATFORM" clang "${FLAGS[@]}" "${objects[@]}" \
  -framework UIKit -framework GameController -framework CoreGraphics -framework Foundation -framework QuartzCore \
  -framework Metal -framework MetalFX -framework ImageIO -framework UniformTypeIdentifiers \
  -framework AVFoundation -framework AVKit -framework AudioToolbox -framework CoreMedia -framework CoreVideo \
  -o "$APP/Fallout3NativeHost"
cp "$ROOT/ios/NativeHostInfo.plist" "$APP/Info.plist"
plutil -lint "$APP/Info.plist"
test "$(xcrun lipo -archs "$APP/Fallout3NativeHost")" = arm64
xcrun vtool -show-build "$APP/Fallout3NativeHost" | tee "$OUT/platform.txt"
grep -Eq 'platform[[:space:]]+IOS$' "$OUT/platform.txt"
xcrun otool -L "$APP/Fallout3NativeHost" | tee "$OUT/dependencies.txt"
if grep -Eq 'AppKit.framework|/opt/homebrew/|/usr/local/|libunicorn|libmtld3d' "$OUT/dependencies.txt"; then exit 1; fi
# Verify archive linkage independently of the public host fixture.
if [[ $PRIVATE -eq 1 ]]; then
    xcrun nm -gU "$APP/Fallout3NativeHost" > "$OUT/aot-symbols.txt"
    for symbol in _rt_fn_addr _rt_fn_ptr _rt_fn_count; do
        grep -Eq "[[:space:]]${symbol}$" "$OUT/aot-symbols.txt"
    done
    if grep -Eq '[[:space:]]_fo3_host_fixture_bytes
if [[ $PRIVATE -eq 0 ]]; then
    STAGE="$(mktemp -d)"; trap 'rm -rf "$STAGE"' EXIT
    mkdir "$STAGE/Payload"; ditto "$APP" "$STAGE/Payload/Fallout3NativeHost.app"
    BIN="$STAGE/Payload/Fallout3NativeHost.app/Fallout3NativeHost"
    if codesign -dv "$BIN" >/dev/null 2>&1; then codesign --remove-signature "$BIN"; fi
    IPA="$OUT/Fallout3NativeHost-0.18.0-fixture-unsigned.ipa"; rm -f "$IPA"
    ditto -c -k --keepParent "$STAGE/Payload" "$IPA"; unzip -tq "$IPA"
    (cd "$OUT" && shasum -a 256 Fallout3NativeHost-0.18.0-fixture-unsigned.ipa > SHA256SUMS.txt)
fi
echo "Native host output: $APP; no device execution verified"
 "$OUT/aot-symbols.txt"; then
        echo "Unexpected public host fixture in private link" >&2; exit 1
    fi
    if [[ $LINK_TEST -eq 1 ]]; then
        /usr/libexec/PlistBuddy -c 'Set :CFBundleDisplayName FO3 AOT Link Test' "$APP/Info.plist"
        /usr/libexec/PlistBuddy -c 'Set :CFBundleIdentifier dev.fallout3ios.aotlinktest' "$APP/Info.plist"
        echo "PASS: synthetic AOT archive linked with private UIKit host; no game code"
    else
        python3 "$ROOT/ios/package-private.py" --app "$APP" --identity "$AOT/AOTIdentity.json" --out "$OUT"
    fi
fi
# Public fixture IPA only; owner-local game IPA is generated separately above.
if [[ $PRIVATE -eq 0 ]]; then
    STAGE="$(mktemp -d)"; trap 'rm -rf "$STAGE"' EXIT
    mkdir "$STAGE/Payload"; ditto "$APP" "$STAGE/Payload/Fallout3NativeHost.app"
    BIN="$STAGE/Payload/Fallout3NativeHost.app/Fallout3NativeHost"
    if codesign -dv "$BIN" >/dev/null 2>&1; then codesign --remove-signature "$BIN"; fi
    IPA="$OUT/Fallout3NativeHost-0.18.0-fixture-unsigned.ipa"; rm -f "$IPA"
    ditto -c -k --keepParent "$STAGE/Payload" "$IPA"; unzip -tq "$IPA"
    (cd "$OUT" && shasum -a 256 Fallout3NativeHost-0.18.0-fixture-unsigned.ipa > SHA256SUMS.txt)
fi
echo "Native host output: $APP; no device execution verified"
