# Project status — 2026-12-17

**Milestone:** 1, native camera SDK. Verified in part on a Pixel 8 and an iPhone 16 Pro Max.

## Results (actual)
| Check | Result |
| --- | --- |
| C++ tests with ASan/UBSan | pass |
| Dart tests | SDK 26 pass; plant app 17 pass |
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
| Change detection and visualisations | Plant growth: iPhone 16 Pro Max runs it on drawn plants (+95.5%, matches the Mac); Android builds only; no real plant yet |
| Plant app (`apps/reframe_plants`): library, saved references, timeline, chart, review screen | Tested on the Mac (10 widget tests, 7 database tests); database and measurement verified on iPhone; screens not yet seen on a phone by the owner; no real plant |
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
1. iPhone: signing resolved.
2. Mount `PencilLive` or repoint the Xcode module cache (affects iOS builds on this Mac).
3. Free disk space.

The local `DEVELOPMENT_TEAM` edit in the example's Xcode project must not be committed.

## Next actions
1. Test alignment with real movement, on a vehicle, hours apart.
2. Test alignment on a real plant with a fixed object in frame, hours and days apart.
3. See docs/PRODUCTION_PLAN.md.
