# Reframe Visual Inspection

> Don't just capture the world. Understand how it changes.

An open-source toolkit and offline app for **repeatable visual inspections**: photograph an
object (a vehicle, a piece of equipment, a rental, a site) from the same view every time, and
see exactly what changed since the last time. Every inspection is hashed and signed, so the
record can be shown to be unchanged afterwards.

**Status: early development, not production ready.** Nothing has been tried on real vehicles
yet. See [project status](docs/PROJECT_STATUS.md) and the [release checklist](docs/RELEASE_CHECKLIST.md).

## The idea

Damage disputes, hand-overs and routine checks all come down to "what did it look like before?".
Phone photos taken freehand can't answer that: the angle, distance and light differ every time.

1. **Baseline.** Photograph each view of an asset once (front, rear, left side, ...).
2. **Re-shoot with guidance.** The camera shows how to line up with the baseline (move closer,
   rotate, shift) and captures automatically once the view matches.
3. **Compare.** The two photos are aligned and differences are marked. Exposure changes and soft
   shadows are ignored; an unrelated view is refused rather than guessed at.
4. **Review.** A person confirms or dismisses each suggestion and adds notes or manual marks.
   The software only suggests; it never decides.
5. **Sign and report.** Photos are hashed (SHA-256), the record is signed (Ed25519), and a PDF
   report is produced. Editing a photo or the record afterwards is detected.

Everything stays on the phone. There is no account, server or analytics.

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
