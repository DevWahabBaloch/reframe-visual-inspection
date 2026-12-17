# Project status — 2026-12-17

**Milestone:** 1, native camera SDK. Checked in part on a Pixel 8 and, by the owner, on an iPhone 16 Pro Max.

## Results (actual)
| Check | Result |
| --- | --- |
| C++ tests with ASan/UBSan | pass |
| Dart tests | 16 pass |
| Android debug and release APK | build |
| Android emulator, CameraX and Camera2 | preview, manual and auto capture pass |
| Pixel 8, `scripts/android_smoke.py` | 8 of 8 capture checks pass |
| iOS simulator debug build | builds; app reports `no_camera` |
| iOS device release compile, unsigned | builds |

## Checklist
Statuses: Not started / In progress / Implemented / Tested / Verified / Blocked.
"Tested" means automated or emulator; "Verified" needs a physical device.

| Requirement | Status |
| --- | --- |
| Pigeon contract | Tested |
| CameraX preview, capture, lifecycle resume | Verified (Pixel 8 only) |
| Camera2 preview, capture, lifecycle resume | Verified (Pixel 8 only) |
| AVFoundation preview, capture, lifecycle | Verified (iPhone 16 Pro Max, owner's manual checks) |
| Permissions | Implemented |
| Capability discovery | Implemented |
| Zoom, torch, flash, focus, exposure offset | Implemented |
| Exposure/WB lock, manual ISO, shutter, focus | Implemented |
| Camera switching (front/back) | Verified (Pixel 8 only) |
| RAW capture | Not started |
| Sensor metadata | In progress (gyro magnitude only) |
| Blur, exposure, motion analysis | Tested |
| Auto-capture state machine | Tested |
| Capture haptics | Implemented |
| Countdown, sound, post-capture quality check | Not started |
| Developer diagnostics | In progress |
| Reference preparation, matching, overlay, guidance | Pixel 8: zoom directions checked. iPhone: owner reports all directions correct |
| Change detection and visualisations | Not started |
| Evidence hashing, signing, export | Not started |
| Assets, inspections, local database | Not started |
| Comparison review and annotations | Not started |
| PDF reports | Not started |
| Design system, onboarding, all app screens | Not started |
| Accessibility and localisation | Not started |
| Accounts, sync, backend | Not started |
| Subscriptions | Not started |
| Security threat model, privacy policy | Not started |
| Native and integration tests | Not started |
| CI workflow | Implemented (never run; no remote) |
| Market research | In progress |
| Publication | Not started (needs owner approval) |

## Dependencies added
CameraX 1.7.0 (camera-core, camera-camera2, camera-lifecycle); pigeon 27.3.0 (dev).

## Bugs
- Fixed: manual capture switched auto capture from disabled to completed (regression test added).
- Fixed (found on Pixel 8): CameraX zoom slider raised cancellation errors.
- Fixed (found on Pixel 8): Camera2 captured 4032x3024 instead of 4080x3072.

## Commands
`flutter create`, `dart run pigeon`, `./scripts/check.sh`, `flutter build apk`,
`./scripts/build_ios.sh`.

## Needs the owner
Device testing on 2026-12-17 did not start:
1. iPhone: resolved; the app was run from Xcode.
2. Pixel 8: resolved by restarting the adb server.
3. Mount `PencilLive` or repoint the Xcode module cache (affects iOS runs on this Mac).
4. Free disk space.

The local `DEVELOPMENT_TEAM` edit in the example's Xcode project must not be committed.

## Next actions
1. Check iPhone photo metadata, flash, tap-to-focus, exposure and a release build.
2. Check left/right, tilt and rotate on the Pixel; test alignment on a vehicle, hours apart.
