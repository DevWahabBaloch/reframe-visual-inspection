# Known limitations

- No physical-device testing. AVFoundation capture has never run.
- No reference alignment, change detection, evidence signing, storage, reports or app.
- Zoom, torch, flash, tap-to-focus, exposure, manual controls and the front camera are
  implemented but untested on both platforms.
- Portrait only: preview rotation is fixed when the camera opens.
- Front-camera mirroring on Android is unverified.
- Quality thresholds are uncalibrated; no final check of the full-resolution photo.
- iOS uses the wide-angle camera only; RAW is not supported on either platform.
- Captured photos stay in app storage until the host app deletes them.
- Android process-death and permission revocation have not been exercised.
