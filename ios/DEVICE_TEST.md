# Fallout 3 iOS 0.9.2 — device test
Use a legitimately provisioned, signed build of the unsigned CI IPA
(iOS 16 or newer). Use Apple's normal signing/development workflow.
No game files are required for checks 1–5. This is not a playable game.

1. Launch the app in landscape. Record ARM64 probe result and any crash.
2. Check Metal readback. Open Metrics and try 50%, 75%, 100% render scales.
3. Tap Audio once. Listen for a quiet half-second tone; record if heard.
4. Open Controls. Move the stick, drag the camera region, hold a button
   while moving, release all touches. If a compatible controller is available,
   connect it and move sticks/press buttons. Close Controls.
5. Optionally select a locally owned MP4/MOV using Video and confirm playback.
6. Optionally import a legally owned supported Fallout 3 installation folder
   and run Boot check. The game itself will not execute.
7. Tap Report, choose Save to Files in the share sheet and send only the JSON
   to the developer. Include notes about sound/video and crashes separately.
   Inspect the report before sharing. Do not send game assets or saves.
8. Background and reopen the app; confirm it returns to the diagnostic screen.

A green build is not evidence that the device tests passed.
AOT linking and production Win32 host integration remain blocked.
