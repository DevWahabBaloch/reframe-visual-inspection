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

## App layer (planned)
Clean Architecture with BLoC, feature-first. Not built yet.

Decisions: [ADR index](adr/).
