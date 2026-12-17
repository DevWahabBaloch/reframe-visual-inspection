import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:reframe_camera/reframe_camera.dart';
import 'package:reframe_camera_platform_interface/reframe_camera_platform_interface.dart';

import 'frames.dart';

/// Test double for the native host; it records calls and nothing more.
class FakeHost extends CameraHostApi {
  final calls = <String>[];
  Completer<CaptureResult> capture = Completer();
  Completer<CameraSession>? initGate;

  CameraSession get _session => CameraSession(
    textureId: 1,
    previewWidth: 4,
    previewHeight: 3,
    rotationDegrees: 90,
    mirrored: false,
    activeBackend: CameraBackend.cameraX,
    cameraId: '0',
  );

  @override
  Future<CameraSession> initialize(CameraConfiguration configuration) {
    calls.add('initialize');
    return initGate?.future ?? Future.value(_session);
  }

  @override
  Future<CameraCapabilities> capabilities() async => CameraCapabilities(
    minZoom: 1,
    maxZoom: 4,
    hasFlash: false,
    hasTorch: false,
    supportsFocusPoint: true,
    minExposureOffset: 0,
    maxExposureOffset: 0,
    exposureOffsetStep: 0,
    supportsExposureLock: false,
    supportsWhiteBalanceLock: false,
    supportsManualExposure: false,
    minIso: 0,
    maxIso: 0,
    minExposureDurationNs: 0,
    maxExposureDurationNs: 0,
    supportsManualFocus: false,
  );

  @override
  Future<CaptureResult> takePicture() {
    calls.add('takePicture');
    return capture.future;
  }

  @override
  Future<int> setReference(String path) async {
    calls.add('setReference $path');
    return 100;
  }

  @override
  Future<void> clearReference() async => calls.add('clearReference');

  @override
  Future<void> dispose() async => calls.add('dispose');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final result = CaptureResult(
    path: '/x.jpg',
    width: 4,
    height: 3,
    capturedAtEpochMs: 0,
  );

  test('initialize is idempotent', () async {
    final host = FakeHost();
    final camera = ReframeCameraController(hostApi: host);
    await Future.wait([camera.initialize(), camera.initialize()]);
    expect(host.calls, ['initialize']);
    expect(camera.isInitialized, isTrue);
    await camera.dispose();
  });

  test('a second capture is refused while one is running', () async {
    final host = FakeHost();
    final camera = ReframeCameraController(hostApi: host);
    await camera.initialize();
    final first = camera.takePicture();
    await expectLater(camera.takePicture(), throwsStateError);
    host.capture.complete(result);
    expect(await first, result);
    expect(host.calls.where((c) => c == 'takePicture'), hasLength(1));
    await camera.dispose();
  });

  test('disposing during initialize releases the camera afterwards', () async {
    final host = FakeHost()..initGate = Completer();
    final camera = ReframeCameraController(hostApi: host);
    final init = camera.initialize();
    final disposed = camera.dispose();
    expect(host.calls, ['initialize']);
    host.initGate!.complete(host._session);
    await init;
    await disposed;
    expect(host.calls, ['initialize', 'dispose']);
    expect(camera.isInitialized, isFalse);
  });

  test('auto capture waits for alignment with the reference', () async {
    final host = FakeHost();
    final camera = ReframeCameraController(hostApi: host);
    await camera.initialize();
    await camera.setReference('/ref.jpg');
    camera.setAutoCapture(true);

    var ms = 0;
    void feed(double offset, int frames) {
      for (var i = 0; i < frames; i++, ms += 100) {
        camera.onFrameAnalysis(
          frame(ms: ms)..alignment = reading(offsetX: offset),
        );
      }
    }

    feed(0.2, 15);
    expect(camera.guidance, Guidance.moveRight);
    expect(host.calls, isNot(contains('takePicture')));
    feed(0, 15);
    expect(camera.guidance, Guidance.aligned);
    expect(host.calls, contains('takePicture'));

    host.capture.complete(result);
    await camera.clearReference();
    expect(camera.guidance, isNull);
    await camera.dispose();
  });

  test('a stale aligned reading does not allow capture', () async {
    final host = FakeHost();
    final camera = ReframeCameraController(hostApi: host);
    await camera.initialize();
    await camera.setReference('/ref.jpg');
    camera.onFrameAnalysis(frame()..alignment = reading());
    camera.setAutoCapture(true);
    for (var ms = 2000; ms < 4000; ms += 100) {
      camera.onFrameAnalysis(frame(ms: ms));
    }
    expect(host.calls, isNot(contains('takePicture')));
    await camera.dispose();
  });

  test('alignment is refused for the front camera', () async {
    final camera = ReframeCameraController(
      lensDirection: LensDirection.front,
      hostApi: FakeHost(),
    );
    await expectLater(camera.setReference('/x.jpg'), throwsUnsupportedError);
  });

  test('manual exposure needs both values', () {
    final camera = ReframeCameraController(hostApi: FakeHost());
    expect(() => camera.setManualExposure(iso: 100), throwsArgumentError);
  });
}
