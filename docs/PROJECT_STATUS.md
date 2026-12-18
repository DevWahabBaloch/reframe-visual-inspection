# Project status — 2026-12-17

**Milestone:** 1, native camera SDK. Verified in part on a Pixel 8 and an iPhone 16 Pro Max.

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
| AVFoundation preview, capture, lifecycle | Capture verified (iPhone 16 Pro Max); lifecycle not checked |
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
| Reference preparation, matching, overlay, guidance | Pixel 8: zoom directions checked. iPhone: fresh reference aligns; simulated directions match |
| Change detection and visualisations | Core tested on synthetic images; runs on iPhone 16 Pro Max (found a drawn mark, ignored exposure and shadow changes, refused an unrelated view); Android builds, not run on a phone; no real vehicle |
| Evidence hashing, signing, export | Tested; Keychain key and tamper detection verified on iPhone 16 Pro Max; Android Keystore not run |
| Assets, inspections, local database | Tested (11 store tests); database round trip verified on iPhone 16 Pro Max |
| Comparison review and annotations | Tested with a stand-in camera (confirm, dismiss, manual marks, notes); not used by a person on a phone |
| PDF reports | Tested (page structure, unreadable photo, unverified evidence); a 208 KB report was produced on iPhone 16 Pro Max; the PDF has not been looked at on a phone |
| Design system, onboarding, all app screens | Implemented; screens tested on the Mac with a stand-in camera; not reviewed by the owner on a phone |
| Accessibility and localisation | Partly: semantic labels on key controls, text scales with the system; English only, no screen-reader pass, PDF text limited to Latin-1 |
| Accounts, sync, backend | Not built, by design (offline-first); owner decision |
| Subscriptions | Not built; needs owner decisions on pricing and store accounts |
| Security threat model, privacy policy | Draft in docs/SECURITY_AND_PRIVACY.md; needs legal review |
| Native and integration tests | Implemented: host C++ tests, 3 Dart packages, on-device tests for alignment and the inspection pipeline |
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
1. iPhone: signing resolved.
2. Mount `PencilLive` or repoint the Xcode module cache (affects iOS builds on this Mac).
3. Free disk space.

The local `DEVELOPMENT_TEAM` edit in the example's Xcode project must not be committed.

## Next actions
1. Test alignment with real movement, on a vehicle, hours apart.
2. Check left/right, tilt and rotate on the Pixel; test alignment on a vehicle, hours apart.
