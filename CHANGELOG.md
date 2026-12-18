# Changelog

## Unreleased
- Added: change detection in the C++ core and `ReframeVision.compareChange` (Android, iOS).
- Added: `apps/reframe_inspect`: assets, baselines, guided inspections, suggested-change review,
  signed evidence, PDF report, onboarding, settings.
- Added: docs for security/privacy (draft) and a release checklist.
- CameraX, Camera2 and AVFoundation engines behind one Pigeon contract.
- C++ luma metrics (sharpness, exposure, contrast, frame difference) with sanitizer tests.
- Quality assessment and auto-capture state machine.
- Changed: redesigned the example camera screen.
- Added: reference alignment (`setReference`, movement guidance, aligned auto capture) using
  OpenCV 4.14.0.
- Fixed: a manual capture no longer arms automatic capture.
- Fixed: CameraX reported an error when a newer zoom request replaced a pending one.
- Fixed: Camera2 skipped full-resolution photo sizes that are not exactly 4:3.
