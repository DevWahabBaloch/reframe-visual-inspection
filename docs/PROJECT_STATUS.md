# Project status — 2026-12-17

**Milestone:** 1, native camera SDK. Android verified in part on a Pixel 8; **iOS not verified**.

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
| AVFoundation preview, capture, lifecycle | Implemented (Blocked: needs iPhone) |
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
| Reference preparation, matching, overlay, guidance | Implemented (C++ and Dart tested; builds for both; not run on a device) |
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
1. iPhone: Personal Team selected in Xcode, but no provisioning profile is created. Confirm
   that Apple ID is signed in under Xcode > Settings > Apple Accounts. A second saved
   account is rejected at login.
2. Pixel 8: resolved by restarting the adb server.
3. Mount `PencilLive` or repoint the Xcode module cache (affects iOS runs on this Mac).
4. Free disk space.

The local `DEVELOPMENT_TEAM` edit in the example's Xcode project must not be committed.

## Next actions
1. Run the example on an iPhone; record results in DEVICE_COMPATIBILITY.md.
2. Try alignment on the Pixel with the rear camera: set a reference, move, zoom and tilt.
