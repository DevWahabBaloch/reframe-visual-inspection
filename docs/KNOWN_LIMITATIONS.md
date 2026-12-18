# Known limitations

- One physical Android device tested (Pixel 8). iOS capture and alignment checked briefly on one iPhone.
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

## Plant app
- Growth is measured from green pixels, not leaf area in real units. Yellowing or brown leaves
  count as "lost", flowers and non-green plants are not measured, and a plant that leans toward
  the light changes shape without growing. Nothing here has been tried on a real plant yet.
- Photos must be taken from the same place. A different spot is refused rather than guessed.
- No reminders, notes, export, backup, accounts or sync. Deleting the app deletes the photos.
- No onboarding, translations or app icon; the name "Reframe Plants" is a working title.
- The Android build compiles but has not been run on a phone since the plant app was added.
- The reference photo needs fixed objects (a pot, shelf or wall) in view, or it cannot guide later photos.
