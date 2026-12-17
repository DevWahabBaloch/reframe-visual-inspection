// Renders the camera screen with a stand-in camera. Set SHOTS=<folder> to also
// write PNG previews of each state (macOS fonts).
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reframe_camera/reframe_camera.dart';
import 'package:reframe_camera_example/ui/camera_page.dart';
import 'package:reframe_camera_example/ui/theme.dart';
import 'package:reframe_camera_platform_interface/reframe_camera_platform_interface.dart';

class FakeHost extends Fake implements CameraHostApi {
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<CameraSession> initialize(CameraConfiguration c) async =>
      CameraSession(
        textureId: 1,
        previewWidth: 1440,
        previewHeight: 1920,
        rotationDegrees: 0,
        mirrored: false,
        activeBackend: CameraBackend.cameraX,
        cameraId: '0',
      );
  @override
  Future<CameraCapabilities> capabilities() async => CameraCapabilities(
    minZoom: 0.5,
    maxZoom: 8,
    hasFlash: true,
    hasTorch: true,
    supportsFocusPoint: true,
    minExposureOffset: -2,
    maxExposureOffset: 2,
    exposureOffsetStep: 0.5,
    supportsExposureLock: true,
    supportsWhiteBalanceLock: true,
    supportsManualExposure: false,
    minIso: 0,
    maxIso: 0,
    minExposureDurationNs: 0,
    maxExposureDurationNs: 0,
    supportsManualFocus: false,
  );
  @override
  Future<int> setReference(String path) async => 200;
  @override
  Future<void> clearReference() async {}
  @override
  Future<void> dispose() async {}
}

FrameAnalysis frame(int ms, {AlignmentReading? alignment, double luma = 120}) =>
    FrameAnalysis(
      timestampNs: ms * 1000000,
      sharpness: 900,
      meanLuma: luma,
      shadowClipped: 0,
      highlightClipped: 0,
      contrast: 50,
      frameDifference: 1,
      angularVelocity: 0.01,
      processingMicros: 1200,
      skippedFrames: 0,
      alignment: alignment,
    );

AlignmentReading reading(double offsetX, double score) => AlignmentReading(
  status: AlignmentStatus.ok,
  score: score,
  offsetX: offsetX,
  offsetY: 0,
  scale: 1,
  rotationDegrees: 0,
  matches: 300,
  inliers: 250,
  processingMicros: 16000,
);

void main() {
  final shots = Platform.environment['SHOTS'];

  setUpAll(() async {
    if (shots == null) return;
    Future<void> font(String family, String path) async {
      final bytes = File(path).readAsBytesSync();
      await (FontLoader(
        family,
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }

    final flutter = Platform.environment['FLUTTER_ROOT']!;
    await font('Roboto', '/System/Library/Fonts/SFNS.ttf');
    await font(
      'MaterialIcons',
      '$flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
  });

  Future<void> snapshot(WidgetTester tester, String name) async {
    expect(tester.takeException(), isNull, reason: name);
    if (shots == null) return;
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const Key('shot')),
    );
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$shots/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  // A small phone and a large one: nothing may overflow on either.
  for (final (device, size) in [
    ('small', const Size(360, 700)),
    ('large', const Size(430, 860)),
  ]) {
    testWidgets('camera screen on a $device phone', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late ReframeCameraController camera;
      await tester.pumpWidget(
        RepaintBoundary(
          key: const Key('shot'),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildTheme(),
            home: CameraPage(
              createCamera: (backend, lens) => camera = ReframeCameraController(
                backend: backend,
                lensDirection: lens,
                hostApi: FakeHost(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      camera.onFrameAnalysis(frame(100));
      await tester.pump();
      expect(find.text('READY'), findsOneWidget);
      expect(find.text('Take a photo to match it'), findsOneWidget);
      await snapshot(tester, '$device-ready');

      camera.onFrameAnalysis(frame(200, luma: 20));
      await tester.pump();
      expect(find.text('TOO DARK'), findsOneWidget);

      // A blank pixel stands in for the reference photo.
      final blank = File('${Directory.systemTemp.path}/reframe_blank.png')
        ..writeAsBytesSync(
          base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJ'
            'AAAAC0lEQVR42mNgAAIAAAUAAen63NgAAAAASUVORK5CYII=',
          ),
        );
      await camera.setReference(blank.path);
      camera.setAutoCapture(true);
      camera.onFrameAnalysis(frame(300, alignment: reading(0.12, 52)));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Move right'), findsOneWidget);
      expect(find.text('Stop matching'), findsOneWidget);
      await snapshot(tester, '$device-guiding');

      for (var ms = 400; ms < 800; ms += 100) {
        camera.onFrameAnalysis(frame(ms, alignment: reading(0, 96)));
      }
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Aligned'), findsOneWidget);
      await snapshot(tester, '$device-aligned');

      await tester.tap(find.byTooltip('Settings'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Developer readout'), findsOneWidget);
      await snapshot(tester, '$device-settings');
    });
  }
}
