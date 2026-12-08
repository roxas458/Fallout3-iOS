# Fallout 3 iOS — 0.17.0 Stability & Crash Recovery

Experimental iOS platform target for MacBeth's Fallout 3 static recompilation pipeline.
This milestone is a standalone native UIKit/Metal smoke-test application, not a playable game.

## Build
On a Mac with full Xcode and an installed iOS SDK, run from the repository root:
```sh
bash ios/build-probe.sh
```
The unsigned arm64 application is written to build/ios-probe/Fallout3Probe.app.
Device installation requires normal Apple code signing. Deployment target: iOS 16.0.
No game files are needed for this probe.

## Architecture
- Preserve the upstream static x86-to-C recompilation and Fallout 3 symbol maps.
- Introduce an iOS-specific UIKit lifecycle and CAMetalLayer surface.
- Initially use a minimal Metal probe; integrate the upstream legacy renderer only after auditing its macOS-only dependencies.
- Replace AppKit, desktop input, process launch, and desktop filesystem assumptions with iOS equivalents.
- Audit guest address space, executable-memory requirements and Unicorn fallback before integrating runtime; no assumption of JIT entitlement.
- Recompile dependencies for iphoneos; never link macOS dylibs into iOS.
- Keep original game files and generated proprietary game code outside the public repository. Users supply their own licensed copy.
- Support upstream known GOG 1.7.0.3 and Steam 1.7.0.4 executable identities; test separately.

## Milestone gates
0.1: compile and link a signed-independent ARM64 UIKit/Metal probe; device test pending.
0.2: runtime portability audit and synthetic guest execution.
0.3: D3D9-to-Metal integration with synthetic rendering tests.
0.4: sandboxed data and save paths.
0.5: audio/video integration.
0.6: touch/controller input.
0.7: game boot and gameplay validation using legally obtained local inputs.
0.8: performance and memory testing.
0.9: integrated signed device validation.
1.0: release only after gameplay and DLC verification.

Do not infer game compatibility from a successful probe build.

## Runtime migration (0.2.0)
The probe now links the actual upstream rt_dispatch.c and host/gheap.c with
an ARM64 synthetic guest function table, using the existing relative
FNVGuestMemory mapping. Nine device-side checks cover 32-bit virtual addresses,
compiled dispatch, x87 conversion, CPUID, monotonic ticks, heap allocation and
reallocation, and traps on missing code/imports. The probe runs once at startup.
Its 4 GiB mapping is virtual, and only a few pages are touched. Device mapping
availability and iOS memory limits still need validation.

The stock Unicorn fallback is deliberately not linked. Unknown guest functions
trap, not silently succeed; additional AOT coverage or an iOS-compatible
non-JIT interpreter is required if Fallout 3 reaches missing functions.
This milestone does not link the PE loader, production Win32 import table,
or generated game code. The upstream desktop launcher, shims and installer are
unchanged. Full iOS compile, signing and device checks remain pending.


## Graphics integration (0.3.0)
The probe builds the upstream sm2msl.c translator without fast math. Two original
synthetic Shader Model 3 bytecode fixtures are translated to MSL and compiled by
Metal. A native pipeline exercises shader reflection, interstage semantics,
vertex/index buffers, an RGBA texture and sampler, an indexed draw to both an
offscreen BGRA render target and the UIKit CAMetalLayer drawable, and asynchronous
GPU readback. The central output pixel is compared to the known source color.
The UI reports failures instead of reporting unverified success.

This is not yet a full D3D9 backend: upstream d3d9.c COM resources and
d3d9_metal.m guest state integration, render states, depth/stencil, compressed
textures, shader cache and all real-game shaders still require porting/validation.
The desktop renderer has optional frame generation, MetalFX and recording
dependencies; none are included in this minimal mobile target. No macOS dylib
is linked. Compile and device tests are pending.


## Game data (0.4.0)
Choose the installation folder containing Fallout3.exe and Data in the Files
document picker. The import is local only, uses security-scoped access and
file coordination, copies the executable, Data tree and optional
Fallout_default.ini into a staging directory, then validates and replaces the
previous installation. Unknown executable SHA-256 identities are rejected.
Case-insensitive filename lookup, regular-file checks, ESM/ESP TES4 and BSA
magic checks, and DLC master presence are implemented. The import does not
parse archive records or prove complete DLC compatibility. Missing DLC masters
are reported, not fatal. No assets or generated game code are uploaded.

Application Support/Fallout3/Game contains the imported installation.
UserDocuments/My Games/Fallout3/Saves and LocalAppData/Fallout3 are independent
of the import; runtimeEnvironment exposes FNV_ROOT, FNV_USER_DIR,
FNV_SAVES_DIR and FNV_PROFILE_INI_DIR matching the existing desktop shims.
These paths are not yet bound to an executing game. No live INI or save
serialization is implemented at this milestone. Imported game data is marked
excluded from device backup on best effort. A replacement needs space for
both installations. Device/provider import tests and Xcode compilation pending.


## Media (0.5.0)
The mobile target now compiles the original MacBeth FNVAudioMixer.c. The Audio
button first exercises its PCM amplitude, end-of-voice, 3D panning and distance
attenuation with a tiny fixture, then uses a 48 kHz stereo AVAudioSourceNode and
AVAudioEngine to render an original quiet half-second tone. The UI distinguishes
mixer results from callback completion; callback completion is not proof of
audible output. No guest calls are made from the audio thread. The upstream
mixer retains its nonblocking trylock, effects and voice API. The diagnostic
stops on interruptions, media-service resets, unplugging a route or application
inactivity; retry is explicit. No background playback entitlement is requested.

The Video button opens a local MP4/MOV via the Files picker, checks for a playable
video track, then presents AVPlayerViewController. This is native AVFoundation
playback, not in-game video integration. DirectSound COM shims, Vorbis/media
decoding, Bink conversion/decoding, in-game frame upload and audio synchronization
remain to be integrated. No game soundtrack or videos are bundled. All Apple SDK
compilation, real-device and audible playback checks are pending.


## Input (0.6.0)
Controls opens a separate diagnostic screen. The virtual stick emits W/A/S/D
through the actual upstream input.c, with dead-zone hysteresis and diagonal
movement. Camera drags emit relative mouse deltas with fractional accumulation
and persisted sensitivity (0.25–4). Nine touch actions map to default PC
bindings; individual touch ownership and cancellation prevent stuck buttons.
A GameController extended profile is sampled into the upstream FNVPadState
using XInput-style axes, triggers and button masks. The first compatible
controller is selected; disconnect and inactivity reset state.
Touch and physical-controller streams are separate; in-game mode arbitration,
remapping, haptics, and exact Fallout 3 bindings still require validation.

Six synthetic checks cover movement, hysteresis, release, fractional deltas,
action mapping and reset. The diagnostic drains input state for visualization
only; it must not run while the game consumes those same events.
No original game runtime or UI is executed. Xcode build and physical
touch/controller tests remain pending.


## Launch compatibility (0.7.0)
Boot check reads the owner-local imported PE32, maps its sections into a
bounded data-only buffer, validates the entry point, enumerates normal
named/ordinal imports and identifies TLS/delay-import directories. It writes
LaunchPreflight.plist to the app Logs directory, with gameExecuted=false and
aotLinked=false. It does not bind or call imports, invoke the entry point or
execute TLS callbacks. The six synthetic C parser cases can be run on a host:
```sh
cc -std=c11 -Wall -Wextra -Werror ios/PEImage.c ios/PEImageTest.c -o /tmp/fo3-pe-test
/tmp/fo3-pe-test
```

For legally owned local inputs prepared using the existing
tools/game_inputs.py pack/unpack pipeline, the new private AOT builder verifies
the file manifest, exact EXE identity and generated entry table, compiles the
translated units with the iphoneos SDK, and creates a static archive and identity
metadata outside the repository:
```sh
python3 ios/build-aot.py /private/path/to/unpacked-inputs --out /private/path/to/new-aot-output
```
The archive is NOT linked to the probe or distributed. A production iOS host
still needs the full Win32 shim tables, TLS/thread setup, renderer integration,
audio/input lifecycle, filesystem binding and verified AOT coverage without
the JIT fallback. No main menu, quests or DLC gameplay have been validated.
Apple SDK and device compilation are pending; no build was started.


## Performance & integration (0.8.0)
The probe uses a compact binary-search dispatch mode selected only by the iOS
build flag FO3_IOS_COMPACT_DISPATCH. It avoids reserving the desktop's
(DISP_HI-DISP_LO)*4 = 50 MiB direct lookup table. This is virtual allocation
avoided, not a measured physical-memory saving; full-game dispatch speed needs
benchmarking before choosing a shipping mode. The upstream default is unchanged.
The runtime probe adds a bounded 100,000-call timing sample.

Metal reuses its tiny offscreen test target/readback buffer, skips redundant
same-size layout renders and limits the diagnostic drawable to selectable
50/75/100% native resolution (75% default). The Metrics button reports process
physical footprint when available, remaining process memory, Metal allocation,
thermal/low-power state, startup and command-completion durations and memory
warnings. It can write a local Performance.plist. Completion time includes
queueing and main-thread callback scheduling, not just GPU execution.
These are synthetic workloads, not Fallout 3 FPS or performance presets for a
working game. Memory-warning handling stops diagnostic audio. No game code
is executed and no new iOS build has been started.

Run portable checks before the next iOS build:
```sh
bash ios/test-host.sh
```
The script checks the PE parser, touch state adapter and script syntax.
The production host, AOT linking, Win32 imports, real D3D9 backend and game
lifecycle remain integration blockers. Next build is a platform validation
build, not a playable release.


## iOS validation (0.9.0)
The dedicated Fallout 3 iOS Validation workflow uses a macos-15 runner and
the iPhoneOS SDK; it runs the portable tests, builds the ARM64 probe and
checks the binary architecture, device platform and framework dependencies.
It packages an unsigned IPA with no original game code or assets and uploads
the IPA, validation receipt and SHA-256 checksum as a seven-day artifact.
Only changes under ios/ or this workflow on main trigger automatic validation;
manual dispatch is also available. The upstream desktop workflows are retained.
Local equivalent:
```sh
bash ios/test-host.sh
bash ios/build-probe.sh
bash ios/package-probe.sh
```
The IPA is NOT a playable game and NOT signed for installation. A successful CI
result verifies compilation/linkage and host tests, not on-device rendering,
audio, touch input, import or original game execution. Device validation and
full game host integration remain separate gates.


## Build stabilization (0.9.1)
The first macOS validation run (47547146775) passed all six PE parser cases,
but the standalone touch-test executable failed to link on Darwin because
input.c references gheap_report. Provide that unused diagnostic hook only in
the standalone test translation unit; the iOS target still links the real
guest heap implementation. Rename the virtual joystick center helper to avoid
overriding UIView.center and interfering with layout. The macos-15 runner is
retained. A new validation run must pass before any IPA is claimed.


### 0.9.1 linker follow-up
Validation run 47600496327 passed the six PE parser and six touch-input cases,
and compiled all iOS translation units. Final linking failed on CGRect/CGSize
symbols. Explicitly link CoreGraphics and verify its dependency in packaging.
The version remains 0.9.1 until a complete validation artifact is produced.


## Device runtime validation (0.9.2)
The 0.9.1 workflow run 47608350207 passed compilation, all twelve portable
checks and IPA packaging. This milestone adds a Report button which exports
a local JSON via the native share sheet. It includes the actual runtime
return value, GPU readback history, last audio/video events, observed touch
and physical controller input, import/preflight status, a temporary
write/read/delete fixture in the sandbox save directory and memory metrics.
It includes no device identifiers, absolute sandbox paths by design, original
assets or save contents; review the report before sharing. Only the tester
can confirm audible sound and actual video playback. Observations not seen
are not proof of failure. No game code is executed.
See ios/DEVICE_TEST.md. The CI runner remains macos-15. Actual device signing,
installation and validation are pending.


## Native game host (0.10.0)
The 0.9.2 platform probe built successfully (run 47608603349). A separate
native-host target now compiles and attempts to link the original MacBeth
host.c, rt_dispatch, actual Win32 shim tables, thread/TEB and heap machinery,
Direct3D 9 legacy Metal renderer and AVFoundation audio/video components.
It excludes the JIT fallback, desktop dynamic mtld3d backend and frame
generation. The iOS CAMetalLayer is supplied by UIKit; desktop displaySync
is not used. The native-host renderer selects three 32 MiB upload rings,
aborting rather than silently wrapping on overflow. Full-game performance
and ring capacity are not validated.

Public build: bash ios/build-native-host.sh
The resulting unsigned fixture IPA uses an original 1 KiB PE32 image,
real import binding and a compiled ARM64 entry that calls two real Win32
shims through IAT (GetCurrentProcessId/GetCurrentThreadId). The tester taps
Run native host fixture once per process. No Fallout 3 executable/code/assets
are in the public target, and CI does not execute this iPhoneOS application.

Private local build on a Mac with full Xcode, after preparing owner-local
AOT inputs via build-aot.py:
```sh
bash ios/build-native-host.sh --private-aot /private/aot --out /private/new-native-host
```
The private target verifies the static archive identity and hashes, links
the actual generated entry table instead of the fixture and checks the
imported Fallout3.exe hash and entry before attempting fnv_run_game.
Normal Apple device signing is required. There is deliberately no public
workflow for generated proprietary inputs. A single boot attempt is
experimental; the original host may trap, exit or crash and cannot safely
restart in-process. Reopen the app to retry. No successful boot has been
observed. The previous diagnostic app remains separate.

Remaining blockers include validating the full new linker target, device
execution, real guest input overlay, missing imports and TLS callback
coverage, lifecycle/worker teardown, licensed local AOT inputs, Vorbis
codecs (not linked), local Bink conversion, Steam integration and actual
menu/gameplay. No assertion of working Fallout 3 is made.

### 0.10.0 initial CI follow-up
Run 47609373561 compiled and packaged the existing 0.9.2 probe but stopped
before compiling the new host: the system Bash 3 treats an empty array
expansion as unbound under set -u. Keep a nonempty public-mode compiler flag.
Upload the independent platform probe before the native-host step, so a host
failure no longer prevents access to the already verified diagnostic artifact.

### 0.10.0 iPhoneOS VM compatibility
Run 47609448804 passed all portable tests and the independent platform probe,
then stopped at scene_camera.c because iPhoneOS 18.5 does not expose
mach_vm.h. On iOS use the SDK-declared vm_read_overwrite with pointer-width
addresses, preserving fault-safe speculative reads. macOS behavior remains
unchanged. The native-host build now collects compile failures across all
translation units before failing the job; it never links partial objects.
New build and physical-device validation are still required.


## 0.10.1 native host stabilization
CI run 47609644124 successfully linked and packaged the original 0.10.0
iPhoneOS host. The fixture now binds 18 real imports and reports seven
groups: IAT, process/thread identity, last error, timer, TLS, guest heap
and event synchronization. The new --host-test mode builds the same common
host sources for ARM64 macOS and executes the original synthetic fixture.
It is a host-side behavioral test, not an iPhoneOS or graphics execution
test. The iPhoneOS artifact still requires signing and device testing.
No real Fallout 3 inputs are supplied or included. The private AOT build
remains unverified and is not part of this CI workflow.


## 0.11.0 Game Boot Integration
Run 47610133019 passed the 0.10.1 iOS build and seven-group ARM64 macOS
behavioral fixture. The new owner-local pipeline uses the exact supported
EXE hash, corresponding MacBeth metadata, installed Ghidra and maintained
emitter. It preserves private per-stage logs and creates a local AOT
archive before linking the private iOS host. No game-derived output is
uploaded by the script or public CI.

On a Mac with full Xcode, installed Ghidra and a licensed supported copy:
```sh
python3 ios/prepare-game.py --exe /path/to/Fallout3.exe \
  --headless /path/to/ghidra/support/analyzeHeadless \
  --out /private/new-fo3-work --jobs 2
```
All intermediate files remain outside Git. The resulting unsigned app
requires normal signing and the matching imported game data. The new
static import audit calls the actual host_find_shim resolver; a name match
does not establish functional parity. Missing imports and TLS/delay flags
are reported, not silently implemented. The public CLI asserts 18/18
fixture imports resolve before guest execution. On-device Boot report
shows static coverage and latest persistent boot milestone, including
memory, image, imports, main thread, entry or trap. It is not crash
symbolication or menu detection. Physical device, owner-local translation
and private application boot remain unverified. No original EXE is available
in CI. Steam services, codecs, real input and other gaps remain.


## 0.12.0 Game Environment Compatibility
Run 47610406460 passed the 0.11.0 public validation. Before private boot,
GameEnvironment checks ESM/ESP and BSA signatures, resolves archive names in
the owner's INI case-insensitively and reports absent configured archives.
It seeds absent Fallout.ini/FalloutPrefs.ini from owner-local configuration
and creates a base-only plugins.txt in LocalAppData/Fallout3 when absent;
existing profile files are not overwritten. Existing plugin lists are
checked for missing masters/plugins. Official DLC masters are listed but
not automatically activated; archive/header checks do not prove gameplay.
Relative Windows paths in FO3_IOS_NATIVE_HOST now use FNV_ROOT rather than
UIKit's working directory; existing save/INI redirections remain. CI adds
four synthetic environment checks and three real resolver checks.

Optional owner-local Ogg/Vorbis support: build the pinned public codec
sources with `python3 tools/build_codecs.py ios --deployment-target 16.0
--out /private/codecs` (one command), then pass
`--codec-prefix /private/codecs/prefix` to prepare-game.py.
The native build validates the manifest and links static libraries plus
their licenses. The public default CI does not build codecs; this optional
path and real game audio remain untested. Original Bink decoding and actual
Gamebryo BSA/ESM parsing, DLC load order and game startup still require
owner-local game inputs and device testing.


## 0.13.0 Game Rendering Compatibility
Run 47610690154 passed the 0.12.0 validation. Mobile native host converts
DXT1/2/3/4/5 and ATI1/2 levels to RGBA8 in the existing Metal upload path,
retaining guest block layout and BC4/5 swizzle. The 64 MiB per-level scratch
limit prevents an unbounded allocation; failed allocations/decodes are
counted. Decoding increases GPU texture storage relative to native BC.
The seven portable cases verify original synthetic blocks, clipped dimensions
and invalid buffer sizes. macOS retains its native BC texture formats.

The iPhone synthetic host now calls the real Direct3DCreate9 shim and guest
COM vtables, creates a 64x64 device, clears to a known color, reads a pixel
through GetRenderTargetData and LockRect, and invokes Present. The ARM64
macOS CPU fixture still runs without requesting a GPU. The iOS render
fixture requires a physical device: a clear/readback success does not
verify actual game shaders or materials. Boot report includes separate
submission, completed/error GPU, actual drawable presentation, missing
drawable, texture decode/failure and peak upload counters. These are
process-local observations, not proof of a responsive game menu.

No original game content is included. Real shaders, texture memory,
allocation failures, full game render and input remain unverified.


## 0.14.0 Native Gameplay Input
Run 47611427126 passed the 0.13.0 public build. The private game host now
has a transparent UIKit touch surface above the Metal view, with movement,
relative look, action buttons, manual arrow/Enter menu navigation, saved
look sensitivity and an explicit Touch/Controller mode selector. The
GameController extended profile is mapped to the original FNVPad/XInput
state. Only one input source is active at a time; switching modes,
backgrounding, disconnecting and guest return release held input. The
gameplay overlay never consumes the DirectInput event queues or mouse
deltas for diagnostics. Focus changes discard stale relative motion while
keeping button transitions. The public native host fixture calls actual
DirectInput COM GetDeviceState and XInputGetState through host thunks;
six checks cover movement/action state, menu transition, relative mouse,
reset, controller state and disconnect. The report distinguishes
observed input from verified gameplay.

This does not implement absolute menu-cursor mapping, text-entry UI,
custom key remapping or hardware rumble. Menu mode is manual and assumes
default keyboard bindings. The overlay and physical input have not been
tested on an iPhone, and no real game menu is verified. Public CI uses
synthetic code, not original Fallout 3.

### 0.14.0 DirectInput fixture ABI correction
Run 47612500166 compiled and packaged the iPhoneOS native host, passed all
previous checks, but failed the input fixture (0/6). The fixture mistakenly
used vtable slot 10 (GetDeviceData) with the slot 9 (GetDeviceState) calling
convention. Use the correct slot, with named constants and explicit thunk
name validation before invoking it. Do not bypass or weaken any input
assertions. No production input mappings are changed by this correction.
Repeat CI to verify the six behavioral checks; device testing remains pending.


## 0.15.0 Audio & Media Compatibility
Run 47613031423 passed the corrected 0.14.0 input tests. The public CI now
builds the pinned public Ogg/Vorbis sources separately for iOS 16 and macOS
ARM64, links the existing guest Vorbisfile bridge, retains codec licenses,
and tests a generated mono signal through native Vorbis encode/decode.
No game audio or media is included. The private local build still accepts
a validated --codec-prefix, and does not automatically download tools.
Five new DirectSound COM tests exercise PCM creation, wrapped Lock/Unlock,
sample mixing/end, looping and stop. The test deliberately suppresses
hardware output and is not an audible-playback test. Mobile output checks
buffer lengths and channels before mixing, tracks starts, errors, route
changes, interruptions and frames; pause/resume and media-service reset
are handled by the mobile native host. The Bink bridge reports cache opens,
missing caches and frame decode results; Vorbis reports opens and bytes.

Owner-local optional media conversion: with an installed FFmpeg supporting
Bink decode and H.264 encode, run
`python3 ios/prepare-media.py --game /path/to/your/Fallout3`.
Original .bik files are untouched; local NativeMedia/*.mp4 is imported
alongside Data. Existing caches are preserved and duplicate stems rejected.
Native Bink decoding is NOT implemented; only converted local media is
supported. Import checks only file shape, not playback or timing.
Real game voice/music/radio, movie timing, physical-device audio output
and private game execution remain unverified. CI must still pass.


## 0.16.0 Performance & Memory Optimization
Run 47613445782 passed the 0.15.0 public validation. This milestone adds
three pre-boot output profiles: Low 854x480 (24 FPS cap), Balanced 960x540
(30), High 1280x720 (30). These are requested sizes, not guaranteed game
resolution or measured speed. The UI persists the selected profile.
Mobile software pacing uses sleep without a busy spin and atomic pressure
policy: Low Power caps at 24, serious thermal or memory warning at 20,
critical thermal at 15. Lower requested caps are retained; after a memory
warning the cap remains reduced for the process. No live guest resize or
unsafe eviction of GPU resources is attempted.

The compact dispatcher uses a 4097-entry (16,388-byte) high-address index
built once, narrowing binary searches while preserving full address coverage
and exact misses. Portable tests exercise 80k synthetic addresses, misses,
edge and empty tables. Compared with 0.15.0 this adds 16 KiB to the compact
lookup; it is not a measured game speedup. The desktop direct table is unchanged.

BC fallback uploads 32 decoded rows at a time instead of a whole mip level,
bounding per-level temporary scratch to 1 MiB at 8192 pixels wide, with
identical RGBA8 destination storage. Three additional portable checks
compare whole and strip decoding and reject invalid ranges. It does not
reduce resident expanded GPU texture storage. Reports now include sampled
process footprint, available memory, Metal allocations, sampled peaks,
thermal state, pressure, FPS cap, observed drawable presentation rate,
GPU time and peak BC scratch. Counters are process-local; timing samples
are not a game benchmark. The existing 96 MiB upload rings are unchanged.
No game files supplied; actual iPhone 13 memory and frame-rate testing
remains pending, as does private AOT/game boot.


## 0.17.0 Stability & Crash Recovery
Run 47615756793 passed all 0.16.0 checks. The mobile host now records guest
trap code, guest address, EIP and missing-import name in a bounded append-only
Trap.log (64 records). A guest ExitProcess is recorded before existing
termination behavior; no unsafe guest stack scan in this path. The trap
handler no longer dereferences speculative guest stack/object addresses
on mobile builds. Unguarded traps abort rather than jump through a null
guard. Native iOS faults use the operating system crash handler, not a
custom signal handler or an unsafe attempt to continue execution.
The original macOS desktop fault diagnostics remain unchanged.

On the next launch, an incomplete or failed boot suggests the Low profile
without auto-starting or altering the saved preference; interruption may
be due to user termination, OS memory pressure or another cause, not
necessarily a crash. Previous boot/trap data is preserved at the next
attempt; the Boot report contains current and prior trap details and
periodically sampled health. Missing static imports are still reported,
not faked; the preflight and binder check table capacity. A returned
or trapped native host is one-shot: release UI input, pause audio and
reopen the application before another attempt. Guest worker teardown
and recovery from native memory corruption remain unsupported.
No automatic save restoration, no watchdog force-kill, no claim of
successful real game startup. The public tests include journal bounds,
classification, sanitized names and a separate process invoking an
intentionally missing synthetic import through the actual host dispatcher.
Physical-device lifecycle and native crash reports are not yet verified.


## 0.18.0 Private Game Build
Run 47624004959 passed all 0.17.0 checks. The public workflow now also
compiles the private UIKit branch and statically links an original
two-function ARM64 test archive. This is a separate, non-uploaded app
with an explicit synthetic label and disabled game boot. Public fixture
IPA remains independent.

For an owner-local build on a Mac with full Xcode, installed Ghidra and
a licensed supported GOG or Steam executable, run:
```sh
python3 ios/prepare-game.py --exe /path/to/Fallout3.exe \
  --headless /path/to/ghidra/support/analyzeHeadless \
  --out /private/new-fo3-work --jobs 2
```
Optional --codec-prefix points at validated iOS 16 codecs. All original
and generated files stay outside Git. The tool records the emitter's
skipped-function count, validates table lengths, entry and digest, links
the archive and verifies symbols, architecture and platform. The private
package allowlists the native executable, Info.plist and codec licenses
only; it excludes original EXE, Data, generated sources and saves.
Output is native-host/Fallout3-iOS-0.18.0-private-unsigned.ipa with
PrivateBuild.json (SHA-256, AOT identity, function count, unsigned/device
untested). Use normal owner signing and import the same licensed game
folder on device. No actual private AOT build was run here; the original
EXE is not available. The emitter can generate fallback stubs that trap
on iOS: successful linking does not imply that all x86 functions were
translated or that the menu works.


## 0.18.1 — Windows private input preparation (tooling)
Run 47989827979 passed the full 0.18.0 validation, including the private
UIKit branch linked with a two-function synthetic archive. This is not
a first game boot. The native host and private IPA version remain 0.18.0.
The new owner-local split pipeline removes the need to run Ghidra on the
same Mac as Xcode. On Windows, from the repository directory:
```bat
py -3 ios\prepare-inputs.py --exe "C:\Games\Fallout 3\Fallout3.exe" --check-only
```
The command reports SHA-256, PE32 identity and support; it does not
execute or alter the EXE. For a supported original, install Ghidra and
its required Java separately, then:
```bat
py -3 ios\prepare-inputs.py --exe "C:\Games\Fallout 3\Fallout3.exe" --headless "C:\Ghidra\support\analyzeHeadless.bat" --out "C:\FO3Private"
```
Use actual paths and a new output directory. Review stage logs and
TransferReceipt.json. Transfer private-inputs.zip and TransferReceipt.json
locally to a Mac you control (never commit or publish them). On that Mac
with full Xcode, use the matching checkout:
```sh
python3 ios/link-inputs.py --archive /private/private-inputs.zip --receipt /private/TransferReceipt.json --out /private/new-fo3-build
```
Optional --codec-prefix is the validated iOS 16 Ogg/Vorbis prefix.
No Windows/Xcode emulation or proprietary cloud build is provided.
The portable tests cover synthetic EXE rejection and batch command quoting;
actual Windows Ghidra execution and real ARM64 compilation remain untested.
First Game Boot (0.19.0) requires the supported owner-local original,
a Mac build environment, ordinary device signing and a physical iPhone.
