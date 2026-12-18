# Changelog

## Unreleased
- CameraX, Camera2 and AVFoundation engines behind one Pigeon contract.
- C++ luma metrics (sharpness, exposure, contrast, frame difference) with sanitizer tests.
- Quality assessment and auto-capture state machine.
- Added: plant growth comparison in the C++ core (host-tested only).
- Changed: redesigned the example camera screen.
- Added: reference alignment (`setReference`, movement guidance, aligned auto capture) using
  OpenCV 4.14.0.
- Fixed: a manual capture no longer arms automatic capture.
- Fixed: CameraX reported an error when a newer zoom request replaced a pending one.
- Fixed: Camera2 skipped full-resolution photo sizes that are not exactly 4:3.
