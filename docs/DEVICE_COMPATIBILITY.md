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

## iPhone 16 Pro Max, iOS 26.5 (2026-12-17, release build)
`integration_test/alignment_device_test.dart`:
- Passed: session starts (AVFoundation, 1320x1760), rear photo 3024x4032, front photo,
  torch calls accepted, unrelated picture and blank reference rejected, no camera errors.
- Alignment ran at 13-17 ms per comparison, but 5 of 7 movement scenarios gave the wrong
  instruction. Offsets changed from step to step, consistent with the phone being moved; this
  is not confirmed. **Alignment accuracy on iOS is not verified**; rerun with the phone propped.
- Not checked: preview appearance, auto capture, resume, flash, focus, manual controls.
