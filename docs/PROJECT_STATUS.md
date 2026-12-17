# Project status — 2026-12-17

**Milestone:** 1, native camera SDK. Code complete, **not verified on physical devices**.

## Results (actual)
| Check | Result |
| --- | --- |
| C++ tests with ASan/UBSan | pass |
| Dart tests | 16 pass |
| Android debug and release APK | build |
| Android emulator, CameraX and Camera2 | preview, manual and auto capture pass |
| iOS simulator debug build | builds; app reports `no_camera` |
| iOS device release compile, unsigned | builds |

## Checklist
Statuses: Not started / In progress / Implemented / Tested / Verified / Blocked.
"Tested" means automated or emulator; "Verified" needs a physical device. Nothing is Verified.

| Requirement | Status |
| --- | --- |
| Pigeon contract | Tested |
| CameraX preview, capture, lifecycle resume | Tested |
| Camera2 preview, capture, lifecycle resume | Tested |
| AVFoundation preview, capture, lifecycle | Implemented (Blocked: needs iPhone) |
| Permissions | Implemented |
| Capability discovery | Implemented |
| Zoom, torch, flash, focus, exposure offset | Implemented |
| Exposure/WB lock, manual ISO, shutter, focus | Implemented |
| Camera switching (front/back) | Implemented |
| RAW capture | Not started |
| Sensor metadata | In progress (gyro magnitude only) |
| Blur, exposure, motion analysis | Tested |
| Auto-capture state machine | Tested |
| Capture haptics | Implemented |
| Countdown, sound, post-capture quality check | Not started |
| Developer diagnostics | In progress |
| Reference preparation, matching, overlay, guidance | Not started |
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

## Commands
`flutter create`, `dart run pigeon`, `./scripts/check.sh`, `flutter build apk`,
`./scripts/build_ios.sh`.

## Needs the owner
1. Unlock the connected Android phone and allow USB debugging.
2. Set a valid iOS signing team in Xcode.
3. Mount `PencilLive` or repoint the Xcode module cache (affects iOS runs on this Mac).
4. Free disk space: it fell to about 11 GB during builds.

## Next actions
1. Run the example on both phones; record results in DEVICE_COMPATIBILITY.md.
2. Decide the iOS OpenCV source (ADR 0003) and build phase 4.
