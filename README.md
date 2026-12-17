# ReFrame

> Don't just capture the world. Understand how it changes.

**Status: early development. Not production ready.** See [project status](docs/PROJECT_STATUS.md).

- **ReFrame Camera SDK** (`packages/`): a Flutter camera plugin written directly on CameraX,
  Camera2 (Kotlin) and AVFoundation (Swift), with a shared C++ frame analyser.
- **ReFrame AI** (`apps/`): an inspection app built on the SDK. Not started.

## What works today

Native preview, photo capture, camera switching, zoom/torch/flash/focus/exposure APIs,
per-frame sharpness, exposure and motion measurements, and stability-based auto capture.
Reference-image alignment is implemented but not yet tried on a device. Change detection is
**not implemented**.

Before building, fetch OpenCV: `./scripts/fetch_opencv.sh ios` for iOS and
`./scripts/fetch_opencv.sh host` for the C++ tests. Android downloads it through Gradle.

## Quick start

```dart
final camera = ReframeCameraController();
if (await camera.requestPermission()) await camera.initialize();

ReframeCameraPreview(controller: camera);   // in your widget tree
camera.captures.listen((photo) => print(photo.path));
camera.setAutoCapture(true);
```

Run the example:

```bash
cd packages/reframe_camera/example && flutter run
```

## Layout

| Path | Contents |
| --- | --- |
| `packages/reframe_camera` | Public Dart API, preview widget, quality and auto-capture logic |
| `packages/reframe_camera_platform_interface` | Pigeon contract |
| `packages/reframe_camera_android` | CameraX and Camera2 engines |
| `packages/reframe_camera_ios` | AVFoundation engine |
| `native/computer_vision` | C++ core (source of truth) and tests |

## Checks

```bash
./scripts/check.sh
```

Licensed under [Apache 2.0](LICENSE).
