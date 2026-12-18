// Runs the native growth comparison on a real phone with drawn plants:
// results go to tmp/reframe_results.txt in the app container.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:reframe_camera/reframe_camera.dart';

final results = File('${Directory.systemTemp.path}/reframe_results.txt');

void log(String message) {
  debugPrint('REFRAME $message');
  results.writeAsStringSync('$message\n', mode: FileMode.append);
}

/// A cluttered shelf with a plant whose leaves have [radius]; the same leaves
/// every time, so a larger radius is the same plant grown.
Future<String> scene(String name, double radius, {double dx = 0}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)
    ..translate(dx, 0)
    ..drawColor(const Color(0xFF968C82), BlendMode.src);
  final clutter = math.Random(5);
  for (var i = 0; i < 240; i++) {
    final v = 40 + clutter.nextInt(160);
    final paint = Paint()..color = Color.fromARGB(255, v + 20, v, v - 20);
    final x = clutter.nextDouble() * 720, y = clutter.nextDouble() * 960;
    i.isEven
        ? canvas.drawCircle(Offset(x, y), 4 + clutter.nextDouble() * 24, paint)
        : canvas.drawRect(
            Rect.fromLTWH(
              x,
              y,
              8 + clutter.nextDouble() * 60,
              8 + clutter.nextDouble() * 40,
            ),
            paint,
          );
  }
  final leaves = math.Random(11);
  for (var i = 0; i < 16; i++) {
    final centre = Offset(
      360 + (leaves.nextDouble() - 0.5) * 240,
      620 - leaves.nextDouble() * 360,
    );
    canvas.drawCircle(
      centre,
      radius * (0.7 + leaves.nextDouble() * 0.6),
      Paint()
        ..color = Color.fromARGB(
          255,
          40 + leaves.nextInt(30),
          150 + leaves.nextInt(50),
          50,
        ),
    );
  }
  final image = await recorder.endRecording().toImage(720, 960);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  final file = File('${Directory.systemTemp.path}/$name.png');
  await file.writeAsBytes(bytes!.buffer.asUint8List());
  return file.path;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('growth comparison on a device', (tester) async {
    if (results.existsSync()) results.deleteSync();
    log('started');
    final vision = ReframeVision();
    final before = await scene('before', 18);
    final after = await scene('after', 26, dx: 14);
    final overlay = '${Directory.systemTemp.path}/change.png';

    final grown = await vision.compareGrowth(
      referencePath: before,
      currentPath: after,
      changeImagePath: overlay,
    );
    log(
      'grown: ${grown.status.name} change ${grown.changePercent.toStringAsFixed(1)} '
      'green ${grown.referenceGreenPercent.toStringAsFixed(1)} -> '
      '${grown.currentGreenPercent.toStringAsFixed(1)} '
      'new ${grown.newPercent.toStringAsFixed(1)} '
      'lost ${grown.lostPercent.toStringAsFixed(1)} inliers ${grown.inliers} '
      '${grown.processingMillis}ms overlay ${File(overlay).existsSync() ? File(overlay).lengthSync() : 'missing'}',
    );
    expect(grown.status, GrowthStatus.ok);
    expect(grown.changePercent, greaterThan(20));
    expect(File(overlay).existsSync(), isTrue);

    final same = await vision.compareGrowth(
      referencePath: before,
      currentPath: before,
    );
    log(
      'same: ${same.status.name} change ${same.changePercent.toStringAsFixed(1)}',
    );
    expect(same.changePercent.abs(), lessThan(2));

    final shrunk = await vision.compareGrowth(
      referencePath: after,
      currentPath: before,
    );
    log(
      'shrunk: ${shrunk.status.name} change ${shrunk.changePercent.toStringAsFixed(1)}',
    );
    expect(shrunk.changePercent, lessThan(-10));

    await expectLater(
      vision.compareGrowth(
        referencePath: before,
        currentPath: '${Directory.systemTemp.path}/missing.png',
      ),
      throwsA(isA<PlatformException>()),
    );
    log('missing file refused');
    log('done');
  });
}
