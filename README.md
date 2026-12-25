# Reframe Visual Inspection

**Photograph something once, then see exactly what changed since.**

An offline Flutter app and camera SDK for repeatable visual inspections of vehicles, equipment, rentals and sites. The camera guides you back to the same view, the two photos are compared on the phone, and the finished inspection is signed so later edits show.

<img src="docs/media/camera.png" width="300" alt="Reframe's guided camera on the iOS simulator: green brackets locked around a drawn test van, reading Aligned, 94 match">

*The guided camera, locked on. iOS simulator with a drawn test image.*

> Early development, not production ready. Nothing has been tried on real vehicles yet. It suggests differences; a person decides what they mean.

## What it does

- **Baseline:** photograph each view of an asset once (front, rear, left side, ...).
- **Re-shoot with guidance:** move closer, rotate or shift until the brackets lock. Auto mode takes the photo for you.
- **Compare:** the photos are aligned and differences marked. Drag between then and now to check.
- **Review:** confirm or dismiss each suggestion, add notes or your own marks.
- **Sign and report:** photos are hashed (SHA-256), the record is signed (Ed25519) and a PDF report is made.
- Everything stays on the phone: no account, server or analytics. Light and dark mode.

## What is in this repository

| Path | What it is |
| --- | --- |
| `apps/reframe_inspect` | The inspection app (Flutter): assets, baselines, guided inspections, review, signed evidence, PDF reports |
| `packages/reframe_camera` | Flutter camera SDK: preview, capture, quality analysis, alignment guidance, auto capture, change detection |
| `packages/reframe_camera_android` | Native Android engine (CameraX and Camera2, Kotlin) |
| `packages/reframe_camera_ios` | Native iOS engine (AVFoundation, Swift) |
| `packages/reframe_camera_platform_interface` | Typed Dart/native contract (Pigeon) |
| `native/computer_vision` | Shared C++ vision core and its tests |

The camera is **not** built on Flutter's `camera` package. It is a custom native engine on each
platform, so the SDK can control frames, focus, exposure and timing directly.

## Tech stack

- **App and SDK:** Flutter 3.41 / Dart 3.11, federated plugin, texture-based native preview
- **Android:** Kotlin, CameraX 1.7, Camera2, JNI, CMake/NDK
- **iOS:** Swift, AVFoundation, CoreMotion, C ABI bridge
- **Computer vision:** C++17 core shared by both platforms, OpenCV 4.14 (ORB features,
  RANSAC homography/similarity, CLAHE, Lab colour differencing, morphology, connected components)
- **Bridge:** Pigeon 27 generated Dart/Kotlin/Swift interfaces
- **Storage and evidence:** SQLite (sqflite), SHA-256 (`crypto`), Ed25519 (`cryptography`),
  Keychain / Android Keystore (`flutter_secure_storage`), PDF generation (`pdf`)
- **Quality:** host C++ tests with AddressSanitizer/UBSan, Dart unit and widget tests,
  on-device integration tests, GitHub Actions CI

## What has been verified

- Camera capture on a Pixel 8 and an iPhone 16 Pro Max.
- Alignment guidance on the Pixel 8; on the iPhone it passed once and was unsteady on reruns.
- Change detection, database, signing, tamper detection and PDF generation ran on the iPhone
  using drawn test images. Thresholds are **uncalibrated against real photos**.
- Not yet done: real-vehicle trials, other phones, Android runs of the inspection app.

Details and limits: [docs/KNOWN_LIMITATIONS.md](docs/KNOWN_LIMITATIONS.md).

## Quick start

```dart
final camera = ReframeCameraController();
if (await camera.requestPermission()) await camera.initialize();

ReframeCameraPreview(controller: camera);   // in your widget tree
camera.captures.listen((photo) => print(photo.path));
camera.setAutoCapture(true);
```

```bash
./scripts/fetch_opencv.sh ios        # iOS only; Android downloads it through Gradle
./scripts/fetch_opencv.sh host       # for the C++ tests
cd apps/reframe_inspect && flutter run
```

## Checks

```bash
./scripts/check.sh
```

## Documentation

[Architecture](docs/ARCHITECTURE.md) · [Computer vision](docs/COMPUTER_VISION.md) ·
[Security and privacy](docs/SECURITY_AND_PRIVACY.md) · [Roadmap](docs/ROADMAP.md) ·
[Development setup](docs/DEVELOPMENT_SETUP.md) · [Contributing](CONTRIBUTING.md)

Licensed under [Apache 2.0](LICENSE).
