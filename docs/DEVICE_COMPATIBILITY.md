# Device compatibility

| Target | Result |
| --- | --- |
| Android 15 emulator (virtual camera) | CameraX and Camera2: preview, manual capture, auto capture, resume |
| iOS 18 simulator | Launches and reports `no_camera` |
| Pixel 8, Android 17 (debug build, 2026-12-17) | CameraX and Camera2: manual capture, auto capture, resume, front-camera capture pass; zoom accepted; 4080x3072 rear, 3264x2448 front |
| Physical iPhone | **Not tested** |

Not verified on the Pixel 8: torch light output, flash, tap-to-focus, exposure, manual
controls, front-camera mirroring, release build.

Alignment on the Pixel 8 (2026-12-17, one indoor scene, debug build): CameraX and Camera2
reached "Aligned" against a just-taken reference; zooming in gave "Move farther away" and
zooming out "Move closer"; auto capture held back while misaligned and took one photo when
aligned. Still-phone residuals were up to about 2 % offset and 2 % size. Not tested: iPhone,
deliberate movement in each direction, changed lighting, returning later to the same subject.

## iPhone 16 Pro Max, iOS 26.5: not verified
Manual checks were reported as passing on 2026-12-17, but later the same day the phone listed
no developer-installed app, no provisioning profile for the example existed, Xcode's
DerivedData held no built app, and command-line signing still failed. The report is therefore
not counted until the build that was run can be identified.
