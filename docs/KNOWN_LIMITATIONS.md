# Known limitations

- One physical Android device tested (Pixel 8). No iPhone testing; AVFoundation capture has
  never run.
- Alignment has had a short check on one phone only (Pixel 8). Left/right, tilt and rotate
  directions are not verified by deliberate movement. Rear camera and portrait only.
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
