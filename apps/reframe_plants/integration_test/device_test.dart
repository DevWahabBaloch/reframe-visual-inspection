// Runs on a phone: real SQLite database, real files, real native growth
// measurement on drawn plants. Results go to tmp/reframe_results.txt.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:reframe_camera/reframe_camera.dart';
import 'package:reframe_plants/data/plant_store.dart';

final results = File('${Directory.systemTemp.path}/reframe_results.txt');

void log(String message) {
  debugPrint('REFRAME $message');
  results.writeAsStringSync('$message\n', mode: FileMode.append);
}

Future<File> scene(String name, double radius) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)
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
    canvas.drawCircle(
      Offset(
        360 + (leaves.nextDouble() - 0.5) * 240,
        620 - leaves.nextDouble() * 360,
      ),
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
  return file;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('plants survive a restart and measure growth', (tester) async {
    if (results.existsSync()) results.deleteSync();
    final documents = await getApplicationDocumentsDirectory();
    final dbPath = p.join(documents.path, 'device_test.db');
    final root = Directory(p.join(documents.path, 'device_test_plants'));
    for (final f in [File(dbPath), File('$dbPath-journal')]) {
      if (f.existsSync()) f.deleteSync();
    }
    if (root.existsSync()) root.deleteSync(recursive: true);

    var store = await PlantStore.open(databasePath: dbPath, root: root);
    final before = await scene('before', 18);
    final after = await scene('after', 26);

    final plant = await store.createPlant(
      name: 'Device plant',
      photoPath: before.path,
      width: 720,
      height: 960,
    );
    final reference = await store.reference(plant);
    final overlay = '${store.plantDirectory(plant.id).path}/change.png';
    final growth = await ReframeVision().compareGrowth(
      referencePath: reference.path,
      currentPath: after.path,
      changeImagePath: overlay,
    );
    log(
      'growth ${growth.status.name} ${growth.changePercent.toStringAsFixed(1)}% '
      '${growth.processingMillis}ms',
    );
    expect(growth.status, GrowthStatus.ok);
    await store.addPhoto(
      plantId: plant.id,
      sourcePath: after.path,
      width: 720,
      height: 960,
      takenAt: DateTime.now().add(const Duration(days: 7)),
      growth: growth,
    );
    await store.close();

    // Reopen as after an app restart.
    store = await PlantStore.open(databasePath: dbPath, root: root);
    final summaries = await store.summaries();
    final photos = await store.photos(plant.id);
    log(
      'after restart: ${summaries.length} plant, ${photos.length} photos, '
      'files ${photos.every((x) => File(x.path).existsSync())}, '
      'overlay ${File(photos.last.changeImagePath!).existsSync()}, '
      'change ${photos.last.changePercent!.toStringAsFixed(1)}%',
    );
    expect(summaries.single.plant.name, 'Device plant');
    expect(photos, hasLength(2));
    expect(photos.last.measured, isTrue);
    expect(photos.last.changePercent, closeTo(growth.changePercent, 0.01));
    expect(photos.every((x) => File(x.path).existsSync()), isTrue);

    await store.deletePlant(plant.id);
    expect(await store.summaries(), isEmpty);
    expect(root.listSync().isEmpty, isTrue);
    await store.close();
    log('deleted cleanly');
    log('done');
  });
}
