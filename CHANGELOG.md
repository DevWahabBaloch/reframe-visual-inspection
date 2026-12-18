# Changelog

## Unreleased
- CameraX, Camera2 and AVFoundation engines behind one Pigeon contract.
- C++ luma metrics (sharpness, exposure, contrast, frame difference) with sanitizer tests.
- Quality assessment and auto-capture state machine.
- Added: plant growth comparison in the C++ core, exposed as `ReframeVision.compareGrowth`
  on Android and iOS (change picture included).
- Added: `apps/reframe_plants`, a plant growth tracker: plant library, first photo as saved
  reference, aligned re-shoot with movement guidance, growth reading, change picture, chart,
  timeline, rename and delete. Data stays on the phone (SQLite plus image files).
- Changed: redesigned the example camera screen.
- Added: reference alignment (`setReference`, movement guidance, aligned auto capture) using
  OpenCV 4.14.0.
- Fixed: a manual capture no longer arms automatic capture.
- Fixed: CameraX reported an error when a newer zoom request replaced a pending one.
- Fixed: Camera2 skipped full-resolution photo sizes that are not exactly 4:3.
