# Known limitations

- One Android phone (Pixel 8) and one iPhone (16 Pro Max, manual checks by the owner).
- Alignment has had short indoor checks only, with a just-taken reference. Rear camera and
  portrait only.
- The official iOS OpenCV framework has no arm64 simulator slice, so the example no longer
  links for Apple Silicon simulators. Building an XCFramework from source would fix it.
- No change detection, evidence signing, storage, reports or app.
- Torch light, flash, tap-to-focus, exposure and manual controls are unverified on both
  platforms.
- Portrait only: preview rotation is fixed when the camera opens.
- Front-camera mirroring on Android is unverified.
- Quality thresholds are uncalibrated; no final check of the full-resolution photo.
- iOS uses the wide-angle camera only; RAW is not supported on either platform.
- Captured photos stay in app storage until the host app deletes them.
- Android process-death and permission revocation have not been exercised.
