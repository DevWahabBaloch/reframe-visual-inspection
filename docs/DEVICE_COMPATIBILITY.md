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
- Alignment, 16-17 ms per comparison. A reference taken immediately before comparing aligned
  with score 99 (offset 0.3 %, scale 1.000, rotation 0.0 deg).
- Against the first photo of the run every reading carried a constant offset (about 10 %
  sideways, 4 % vertical, 1 deg), also on a second comparison later, so the phone most likely
  shifted just after that photo. After subtracting it, the zoom, left, right and both
  rotation scenarios matched the simulated change. Movement was simulated, not physical; up,
  down and real viewpoint changes were not tested. The test reports these as failures.
- Not checked: preview appearance, auto capture, resume, flash, focus, manual controls.

Rerun 2026-12-18, phone propped and left to settle for 10 s first: all scenarios passed (same
view 98, fresh reference 98, zoom, simulated left/right/rotation, unrelated and blank rejected).
The simulated left shift read 4.8 % instead of 10 %, so magnitudes are not yet trustworthy to
better than about 5 %. Movement was still simulated; up and down were not tested.
