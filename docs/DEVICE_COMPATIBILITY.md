# Device compatibility

| Target | Result |
| --- | --- |
| Android 15 emulator (virtual camera) | CameraX and Camera2: preview, manual capture, auto capture, resume |
| iOS 18 simulator | Launches and reports `no_camera` |
| Pixel 8, Android 17 (debug build, 2026-12-17) | CameraX and Camera2: manual capture, auto capture, resume, front-camera capture pass; zoom accepted; 4080x3072 rear, 3264x2448 front |
| Physical iPhone | **Not tested** |

Not verified on the Pixel 8: torch light output, flash, tap-to-focus, exposure, manual
controls, front-camera mirroring, release build.
