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

## Inspection app
- Never used on a real vehicle. The comparison was only tested on drawn images; its false-alarm
  and miss rates on real photos are unknown.
- Times come from the phone's clock. A signature proves the record is unchanged since the
  device signed it; it does not prove when or where the photos were taken, and whoever has the
  phone can make a new inspection. It is not a legal evidence guarantee.
- Photos are not stripped of or checked for location data; the report does not include GPS.
- Everything lives on the phone. No backup, sync or multi-user access; deleting the app deletes
  the data. Reports must be shared out to survive.
- PDF text is limited to Latin-1 characters (others print as ?). English only.
- A PDF cannot be viewed in the app; it opens through the system share sheet.
- Android: builds (debug and release; arm64 release 48 MB) but has not run on a phone since
  change detection and the app were added. The Android Keystore path is untested.
- No subscriptions, accounts, crash reporting or analytics, by design. Support and legal
  texts are drafts.
