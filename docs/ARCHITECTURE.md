# Architecture

```
Flutter UI ── ReframeCameraController ── quality + auto-capture (pure Dart)
                      │ Pigeon (commands, small analysis results)
        ┌─────────────┴──────────────┐
 Android plugin                 iOS plugin
 CameraX | Camera2              AVFoundation
        └──────── C++ luma metrics ──┘
```

Frames never cross into Dart. The preview goes to a Flutter texture; analysis reads the luma
plane in place and sends about ten small messages per second.

## Threads
| Work | Android | iOS |
| --- | --- | --- |
| Commands | main | main, hopping to `session` queue |
| Camera state | CameraX internal / `reframe-camera2` | `dev.reframe.camera.session` |
| Analysis | single analysis executor / thread | `dev.reframe.camera.video` |

## Backends (Android)
`automatic` means CameraX. It handles lifecycle and vendor quirks, and Camera2 interop covers
manual ISO, exposure and focus. `camera2` is a separate engine for direct control of the
session, precapture sequence and JPEG reader. Only one engine exists at a time, so the two
never compete for the device.

## Back-pressure
CameraX `KEEP_ONLY_LATEST`; Camera2 `acquireLatestImage`; AVFoundation
`alwaysDiscardsLateVideoFrames`. No queue can grow.

## App layer (`apps/reframe_inspect`)
Plain Flutter with a small service layer, no state-management package:
- `data/store.dart`: SQLite (sqflite) plus files. Assets, views, baselines, inspections,
  photos, findings. Completed inspections are immutable.
- `data/evidence.dart`: SHA-256 per photo; an Ed25519 signature over a canonical JSON manifest;
  the key is created on first use and kept in the Keychain / Keystore.
- `data/report.dart`: the PDF; `data/report_service.dart` ties it to the store.
- `ui/`: screens. The camera screen is reused from the SDK example's design.
The SDK stays subject-neutral; the app is where vehicles/equipment inspection lives.

Decisions: [ADR index](adr/).
