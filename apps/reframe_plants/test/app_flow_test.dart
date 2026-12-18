// Walks through the app with a stand-in camera and a real (in-memory) database:
// add a plant, photograph it again, see the measurement, delete it.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:reframe_camera/reframe_camera.dart';
import 'package:reframe_camera_platform_interface/reframe_camera_platform_interface.dart';
import 'package:reframe_plants/data/plant_store.dart';
import 'package:reframe_plants/data/services.dart';
import 'package:reframe_plants/main.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// A valid 1x1 PNG so Image.file can decode it.
final _png = const [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x30,
  0x58,
  0x10,
  0xF0,
  0x1F,
  0x00,
  0x04,
  0x44,
  0x02,
  0x20,
  0xB8,
  0x76,
  0xF4,
  0x5C,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
];

class FakeHost extends Fake implements CameraHostApi {
  FakeHost(this.dir);
  final Directory dir;
  int shots = 0;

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
    minZoom: 1,
    maxZoom: 4,
    hasFlash: false,
    hasTorch: false,
    supportsFocusPoint: false,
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
  Future<CaptureResult> takePicture() async {
    final file = File(p.join(dir.path, 'shot${shots++}.png'))
      ..writeAsBytesSync(_png);
    return CaptureResult(
      path: file.path,
      width: 1,
      height: 1,
      capturedAtEpochMs: 0,
    );
  }

  @override
  Future<int> setReference(String path) async => 200;
  @override
  Future<void> clearReference() async {}
  @override
  Future<void> dispose() async {}
}

class FakeVision extends ReframeVision {
  FakeVision() : super(hostApi: _Unused());
  GrowthStatus status = GrowthStatus.ok;

  @override
  Future<GrowthReading> compareGrowth({
    required String referencePath,
    required String currentPath,
    String? changeImagePath,
  }) async => GrowthReading(
    status: status,
    referenceGreenPercent: 5,
    currentGreenPercent: 6,
    changePercent: status == GrowthStatus.ok ? 20 : 0,
    newPercent: 1.2,
    lostPercent: 0.2,
    comparedPercent: 90,
    inliers: 300,
    processingMillis: 25,
  );
}

class _Unused extends Fake implements CameraHostApi {}

void main() {
  sqfliteFfiInit();

  // The default test font is far wider than real text and hides real layout
  // problems, so use the system fonts when they exist (macOS).
  setUpAll(() async {
    Future<void> font(String family, String path) async {
      final file = File(path);
      if (!file.existsSync()) return;
      await (FontLoader(family)..addFont(
            Future.value(ByteData.sublistView(file.readAsBytesSync())),
          ))
          .load();
    }

    await font('Roboto', '/System/Library/Fonts/SFNS.ttf');
    await font(
      'MaterialIcons',
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
  });

  late Directory temp;
  late PlantStore store;
  late FakeVision vision;

  setUp(() async {
    temp = Directory.systemTemp.createTempSync('flow');
    vision = FakeVision();
    store = (await PlantStore.open(
      databasePath: inMemoryDatabasePath,
      root: Directory(p.join(temp.path, 'store')),
      factory: databaseFactoryFfi,
    ));
  });

  tearDown(() async {
    await store.close();
    temp.deleteSync(recursive: true);
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 120)),
      );
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  Future<void> launch(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(1080, 2200)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      PlantsApp(
        services: Services(
          store: store,
          vision: vision,
          createCamera: (lens) => ReframeCameraController(
            lensDirection: lens,
            hostApi: FakeHost(temp),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('empty library explains the three steps', (tester) async {
    await launch(tester);
    expect(find.text('Your plants'), findsOneWidget);
    expect(find.textContaining('Take a first photo'), findsOneWidget);
    expect(find.text('Add a plant'), findsOneWidget);
  });

  testWidgets('add a plant, photograph it again, delete it', (tester) async {
    await launch(tester);

    await tester.tap(find.text('Add a plant'));
    await settle(tester);
    expect(find.text('Save plant'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
      reason: 'needs a name and a photo first',
    );

    await tester.enterText(find.byType(TextField), 'Monstera');
    await tester.tap(find.text('Take the first photo'));
    await settle(tester);
    expect(find.textContaining('Frame the whole plant'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Take photo').first);
    await settle(tester);
    expect(find.text('Retake'), findsOneWidget);

    await tester.tap(find.text('Save plant'));
    await settle(tester);

    // Lands on the plant page with only the reference photo.
    expect(find.text('Monstera'), findsOneWidget);
    expect(find.text('Reference'), findsOneWidget);
    expect(find.text('Photograph now'), findsOneWidget);

    await tester.tap(find.text('Photograph now'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Take photo').first);
    await settle(tester);

    // The review shows the measurement; save it.
    expect(find.text('+20%'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await settle(tester);

    expect(find.textContaining('2 photos'), findsOneWidget);
    expect(find.text('+20%'), findsWidgets);

    // The chart exposes its summary to screen readers.
    expect(
      find.bySemanticsLabel(RegExp('Growth chart. Latest change \\+20%')),
      findsOneWidget,
    );

    final plants = await tester.runAsync(store.summaries);
    expect(plants!.single.photoCount, 2);

    await tester.tap(find.byTooltip('More'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byType(PopupMenuItem<String>).last);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await settle(tester);

    expect(find.text('Your plants'), findsOneWidget);
    expect((await tester.runAsync(store.summaries))!, isEmpty);
  });

  testWidgets('a photo that does not match can be retaken or saved', (
    tester,
  ) async {
    final plant = (await tester.runAsync(() async {
      final source = File(p.join(temp.path, 'seed.png'))
        ..writeAsBytesSync(_png);
      return store.createPlant(
        name: 'Fern',
        photoPath: source.path,
        width: 1,
        height: 1,
      );
    }))!;
    expect(plant.name, 'Fern');
    vision.status = GrowthStatus.notAligned;
    await launch(tester);

    await tester.tap(find.text('Fern'));
    await settle(tester);
    await tester.tap(find.text('Photograph now'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Take photo').first);
    await settle(tester);

    expect(
      find.textContaining('does not look like the same spot'),
      findsOneWidget,
    );
    expect(find.text('Save without measuring'), findsOneWidget);
    await tester.tap(find.text('Retake'));
    await settle(tester);
    expect(
      find.bySemanticsLabel('Take photo'),
      findsWidgets,
      reason: 'back in the camera',
    );
  });
}
