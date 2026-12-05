# Fallout 3 iOS — 0.3.0 Metal Graphics Integration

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
