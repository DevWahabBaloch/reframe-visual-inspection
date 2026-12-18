// Runs on a phone: real SQLite, real files, the real native change detection,
// the Keychain/Keystore signing key and the real PDF. Drawn "vehicle panel"
// images stand in for photos. Results go to tmp/reframe_results.txt.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:reframe_camera/reframe_camera.dart';
import 'package:reframe_inspect/data/evidence.dart';
import 'package:reframe_inspect/data/models.dart';
import 'package:reframe_inspect/data/report_service.dart';
import 'package:reframe_inspect/data/services.dart';
import 'package:reframe_inspect/data/store.dart';
import 'package:reframe_inspect/main.dart' show SecureKeyStore;

final results = File('${Directory.systemTemp.path}/reframe_results.txt');

void log(String message) {
  debugPrint('REFRAME $message');
  results.writeAsStringSync('$message\n', mode: FileMode.append);
}

Future<File> panel(
  String name, {
  bool mark = false,
  double dx = 0,
  int seed = 3,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)
    ..translate(dx, 0)
    ..drawColor(const Color(0xFF8C2828), BlendMode.src);
  final rng = math.Random(seed);
  for (var i = 0; i < 220; i++) {
    final v = 30 + rng.nextInt(200);
    final paint = Paint()
      ..color = Color.fromARGB(255, v, (v * 0.8).round(), (v * 0.7).round());
    final x = rng.nextDouble() * 720, y = rng.nextDouble() * 960;
    i.isEven
        ? canvas.drawCircle(Offset(x, y), 4 + rng.nextDouble() * 24, paint)
        : canvas.drawRect(
            Rect.fromLTWH(
              x,
              y,
              8 + rng.nextDouble() * 60,
              8 + rng.nextDouble() * 40,
            ),
            paint,
          );
  }
  if (mark) {
    canvas.drawOval(
      const Rect.fromLTWH(430, 560, 110, 60),
      Paint()..color = const Color(0xFF1E1414),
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

  testWidgets('inspect, sign, verify and report on a device', (tester) async {
    if (results.existsSync()) results.deleteSync();
    log('started');
    final documents = await getApplicationDocumentsDirectory();
    final dbPath = p.join(documents.path, 'device_test.db');
    final root = Directory(p.join(documents.path, 'device_test'));
    for (final f in [File(dbPath), File('$dbPath-journal')]) {
      if (f.existsSync()) f.deleteSync();
    }
    if (root.existsSync()) root.deleteSync(recursive: true);

    var store = await InspectStore.open(databasePath: dbPath, root: root);
    final signer = EvidenceSigner(SecureKeyStore());
    final key = await signer.publicKey();
    final again = await EvidenceSigner(SecureKeyStore()).publicKey();
    log('keychain key persists: ${key == again}');
    expect(again, key);

    final asset = await store.createAsset(
      name: 'Device van',
      viewpoints: ['Front', 'Rear'],
    );
    final views = await store.viewpoints(asset.id);
    final baselineFront = await panel('base_front');
    final baselineRear = await panel('base_rear', seed: 8);
    var front = await store.setBaseline(views[0], baselineFront.path);
    final rear = await store.setBaseline(views[1], baselineRear.path);

    final inspection = await store.startInspection(
      assetId: asset.id,
      label: 'Check-in',
      inspector: 'Device test',
    );
    final vision = ReframeVision();

    Future<void> shoot(dynamic view, File shot, {String? expect}) async {
      final overlay =
          '${store.inspectionDirectory(asset.id, inspection.id).path}/tmp.png';
      final change = await vision.compareChange(
        referencePath: view.photoPath as String,
        currentPath: shot.path,
        overlayPath: overlay,
      );
      log(
        '${view.name}: ${change.status.name} regions ${change.regions.length} '
        'changed ${change.changedPercent.toStringAsFixed(2)}% '
        'inliers ${change.inliers} ${change.processingMillis}ms',
      );
      await store.addPhoto(
        inspection: inspection,
        view: view,
        sourcePath: shot.path,
        takenAt: DateTime.now(),
        change: change,
      );
    }

    // Front: the same view with a new dark mark and the phone a little off.
    await shoot(front, await panel('after_front', mark: true, dx: 9));
    // Rear: unchanged.
    await shoot(rear, await panel('after_rear', seed: 8));

    var photos = await store.photos(inspection.id);
    final frontPhoto = photos.firstWhere((x) => x.viewpointName == 'Front');
    final rearPhoto = photos.firstWhere((x) => x.viewpointName == 'Rear');
    log(
      'front compared ${frontPhoto.comparison.name}, ${frontPhoto.findings.length} suggested',
    );
    log(
      'rear compared ${rearPhoto.comparison.name}, ${rearPhoto.findings.length} suggested',
    );
    expect(frontPhoto.comparison, Comparison.compared);
    expect(frontPhoto.findings, isNotEmpty);
    expect(rearPhoto.findings.length, lessThanOrEqualTo(1));

    for (final ph in photos) {
      for (final f in ph.findings) {
        await store.decide(
          f,
          ph == frontPhoto ? Decision.confirmed : Decision.dismissed,
        );
      }
    }
    final done = await store.complete(inspection.id, signer);
    log('signed: ${done.signature != null}');
    final report = await makeReport(
      Services(
        store: store,
        signer: signer,
        share: (path, subject) async {},
        vision: vision,
      ),
      done.id,
    );
    final size = File(report).lengthSync();
    log('report ${(size / 1024).round()} KB');
    expect(size, greaterThan(5000));

    // Reopen as after an app restart; evidence must still verify.
    await store.close();
    store = await InspectStore.open(databasePath: dbPath, root: root);
    var v = await store.verify(done.id);
    log('after restart: verify ok ${v.ok}');
    expect(v.ok, isTrue);

    // Tampering with a photo is caught.
    final target = File((await store.photos(done.id)).first.path);
    final original = target.readAsBytesSync();
    target.writeAsBytesSync([...original, 0]);
    v = await store.verify(done.id);
    log('tampered photo detected: ${!v.ok} (${v.changedFiles.length} changed)');
    expect(v.ok, isFalse);
    target.writeAsBytesSync(original);

    // A different vehicle view is refused rather than compared.
    final other = await panel('other', seed: 77);
    final refused = await vision.compareChange(
      referencePath: front.photoPath!,
      currentPath: other.path,
    );
    log('unrelated photo: ${refused.status.name}');
    expect(refused.status, ChangeStatus.notAligned);

    await store.deleteEverything();
    await store.close();
    log('done');
  });
}
