# Development setup

Verified on 2026-12-17: macOS 27.0.1 (Apple Silicon), Flutter 3.41.9, Dart 3.11.5, Xcode 27.0,
Swift 6.4, CocoaPods 1.16.2, Android SDK 36.1.0, NDK 28.2, CMake 3.22.1 (Android SDK),
Gradle 8.14, AGP 8.11.1, Kotlin 2.2.20, JDK 21. No global tool was upgraded.

```bash
./scripts/check.sh
```

```bash
./scripts/build_ios.sh
```

- iOS minimum is 15.0 for the example app (Xcode 27 rejects lower).
- On this Mac, `~/Library/Developer/Xcode/DerivedData/ModuleCache.noindex` is a symlink to
  `/Volumes/PencilLive`. While that drive is unmounted, plain `flutter build ios` and
  `flutter run` on iOS fail with "unable to write module session file".
  `scripts/build_ios.sh` avoids it with a local DerivedData folder.
- Device signing: Flutter reports the saved signing certificate is not a valid development
  certificate. Set a team in Xcode before running on an iPhone, and do not commit it.

## OpenCV
`./scripts/fetch_opencv.sh ios` (about 75 MB download, 250 MB unpacked) is required before an
iOS build. `./scripts/fetch_opencv.sh host` builds what `scripts/test_native.sh` needs.
