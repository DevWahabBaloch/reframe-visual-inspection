// Walks through the app with a stand-in camera and a real (in-memory)
// database: onboarding, an asset, baselines, an inspection with a suggested
// change, signing, the evidence check and the report.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:reframe_camera/reframe_camera.dart';
import 'package:reframe_camera_platform_interface/reframe_camera_platform_interface.dart';
import 'package:reframe_inspect/data/evidence.dart';
import 'package:reframe_inspect/data/models.dart';
import 'package:reframe_inspect/data/services.dart';
import 'package:reframe_inspect/data/store.dart';
import 'package:reframe_inspect/main.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// A valid 4x3 PNG so Image.file can decode it.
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
  0x04,
  0x00,
  0x00,
  0x00,
  0x03,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0xB4,
  0xF4,
  0xAE,
  0xC6,
  0x00,
  0x00,
  0x00,
  0x12,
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
  0x19,
  0x33,
  0x10,
  0x14,
  0x00,
  0x00,
  0x7C,
  0xB1,
  0x19,
  0x75,
  0x53,
  0x9A,
  0x95,
  0x1A,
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
  static int shots = 0;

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
      width: 4,
      height: 3,
      capturedAtEpochMs: DateTime(2026, 5, 1, 9, shots).millisecondsSinceEpoch,
    );
  }

  @override
  Future<int> setReference(String path) async => 200;
  @override
  Future<void> clearReference() async {}
  @override
  Future<void> dispose() async {}
}

class _Unused extends Fake implements CameraHostApi {}

/// First comparison finds one area, later ones find nothing.
class FakeVision extends ReframeVision {
  FakeVision() : super(hostApi: _Unused());
  int calls = 0;
  ChangeStatus status = ChangeStatus.ok;

  @override
  Future<ChangeReading> compareChange({
    required String referencePath,
    required String currentPath,
    String? overlayPath,
  }) async {
    calls++;
    final found = status == ChangeStatus.ok && calls == 1;
    return ChangeReading(
      status: status,
      inliers: 200,
      comparedPercent: 92,
      changedPercent: found ? 1.4 : 0,
      regions: found
          ? [
              ChangeRegion(
                x: 0.3,
                y: 0.4,
                width: 0.2,
                height: 0.1,
                areaPercent: 1.4,
                strength: 0.8,
              ),
            ]
          : [],
      processingMillis: 30,
    );
  }
}

Uint8List _jpeg(String path, int max) {
  final image = img.Image(width: 40, height: 30);
  img.fill(image, color: img.ColorRgb8(80, 120, 170));
  return Uint8List.fromList(img.encodeJpg(image));
}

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
  late InspectStore store;
  late FakeVision vision;
  late List<String> shared;

  setUp(() async {
    temp = Directory.systemTemp.createTempSync('flow');
    vision = FakeVision();
    shared = [];
    store = await InspectStore.open(
      databasePath: inMemoryDatabasePath,
      root: Directory(p.join(temp.path, 'store')),
      factory: databaseFactoryFfi,
    );
  });

  tearDown(() async {
    await store.close();
    temp.deleteSync(recursive: true);
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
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
      ReframeApp(
        services: Services(
          store: store,
          signer: EvidenceSigner(MemoryKeyStore()),
          share: (path, subject) async => shared.add(path),
          vision: vision,
          prepare: (path, max) async => _jpeg(path, max),
          createCamera: (lens) => ReframeCameraController(
            lensDirection: lens,
            hostApi: FakeHost(temp),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Future<Asset> seed(WidgetTester tester) async =>
      (await tester.runAsync(() async {
        final asset = await store.createAsset(
          name: 'Van 12',
          kind: 'Van',
          viewpoints: ['Front', 'Rear'],
        );
        for (final v in await store.viewpoints(asset.id)) {
          final f = File(p.join(temp.path, 'base_${v.id}.png'))
            ..writeAsBytesSync(_png);
          await store.setBaseline(v, f.path);
        }
        await store.putSetting('onboarded', 'yes');
        await store.putSetting('inspector', 'Sam');
        return asset;
      }))!;

  testWidgets('first run: onboarding, then an empty home', (tester) async {
    await launch(tester);
    expect(find.text('Photograph it once'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await settle(tester);
    await tester.tap(find.text('Next'));
    await settle(tester);
    await tester.tap(find.text('Next'));
    await settle(tester);
    expect(find.text('Stays on your phone'), findsOneWidget);
    await tester.tap(find.text('Get started'));
    await settle(tester);
    expect(find.text('Your assets'), findsOneWidget);
    expect(find.text('Add an asset'), findsOneWidget);
    expect(await tester.runAsync(() => store.setting('onboarded')), 'yes');
  });

  testWidgets('add an asset and take a baseline photo', (tester) async {
    await tester.runAsync(() => store.putSetting('onboarded', 'yes'));
    await launch(tester);
    await tester.tap(find.text('Add an asset'));
    await settle(tester);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.enterText(find.byType(TextField).first, 'Car AB12');
    await tester.pump();
    await tester.tap(find.text('Save asset'));
    await settle(tester);
    expect(find.text('Take a baseline photo first'), findsOneWidget);

    await tester.tap(find.text('Front').first);
    await settle(tester);
    expect(
      find.textContaining('Stand where you will stand next time'),
      findsOneWidget,
    );
    await tester.tap(find.bySemanticsLabel('Take photo').first);
    await settle(tester);

    expect(find.text('New inspection'), findsOneWidget);
    final views = (await tester.runAsync(() async {
      final a = (await store.assets()).single.asset;
      return store.viewpoints(a.id);
    }))!;
    expect(views.where((v) => v.hasBaseline), hasLength(1));
    expect(views.first.sha256, isNotNull);
  });

  testWidgets('inspect, review a suggested change, sign, verify, share', (
    tester,
  ) async {
    final asset = await seed(tester);
    await launch(tester);
    await tester.tap(find.text('Van 12'));
    await settle(tester);

    await tester.tap(find.text('New inspection'));
    await settle(tester);
    await tester.tap(find.text('Check-in'));
    await settle(tester);
    expect(find.textContaining('0 of 2 views photographed'), findsOneWidget);

    // Front: the comparison suggests one area.
    await tester.tap(find.text('Photograph Front'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Take photo').first);
    await settle(tester);
    expect(
      find.textContaining('1 suggested area needs your decision'),
      findsOneWidget,
    );
    await tester.tap(find.text('Confirm'));
    await settle(tester);
    expect(find.text('1 confirmed'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await settle(tester);

    // Rear: nothing found.
    await tester.tap(find.text('Photograph Rear'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Take photo').first);
    await settle(tester);
    expect(find.textContaining('0 confirmed'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await settle(tester);

    await tester.tap(find.text('Review and finish'));
    await settle(tester);
    expect(find.textContaining('2 photos'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Fuel full');
    await tester.tap(find.text('Sign and finish'));
    for (
      var i = 0;
      i < 40 && find.text('Evidence intact').evaluate().isEmpty;
      i++
    ) {
      await settle(tester);
    }

    expect(find.text('Evidence intact'), findsOneWidget);
    expect(find.text('Fuel full'), findsOneWidget);
    await tester.tap(find.text('Share report (PDF)'));
    await settle(tester);
    expect(shared, hasLength(1));
    final bytes = File(shared.single).readAsBytesSync();
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');

    final done = (await tester.runAsync(
      () => store.inspections(asset.id),
    ))!.single;
    expect(done.isComplete, isTrue);
    expect(done.reportPath, isNotNull);
  });

  testWidgets(
    'a photo that does not match the baseline is flagged, not compared',
    (tester) async {
      await seed(tester);
      vision.status = ChangeStatus.notAligned;
      await launch(tester);
      await tester.tap(find.text('Van 12'));
      await settle(tester);
      await tester.tap(find.text('New inspection'));
      await settle(tester);
      await tester.tap(find.text('Routine check'));
      await settle(tester);
      await tester.tap(find.text('Photograph Front'));
      await settle(tester);
      await tester.tap(find.bySemanticsLabel('Take photo').first);
      await settle(tester);
      expect(
        find.textContaining('does not match the baseline view'),
        findsOneWidget,
      );
      await tester.tap(find.text('Retake'));
      await settle(tester);
      expect(
        find.bySemanticsLabel('Take photo'),
        findsWidgets,
        reason: 'back in the camera',
      );
    },
  );

  testWidgets('settings: inspector name is saved; delete all data clears it', (
    tester,
  ) async {
    await seed(tester);
    await launch(tester);
    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'Alex Ng');
    await tester.pump();
    expect(await tester.runAsync(() => store.setting('inspector')), 'Alex Ng');
    await tester.scrollUntilVisible(
      find.text('Delete all data'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Delete all data'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Delete all data'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Delete everything'));
    await settle(tester);
    expect(find.text('Your assets'), findsOneWidget);
    expect(await tester.runAsync(() => store.assets()), isEmpty);
  });
}
