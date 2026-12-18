import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:reframe_camera/reframe_camera.dart';
import 'package:reframe_inspect/data/evidence.dart';
import 'package:reframe_inspect/data/models.dart';
import 'package:reframe_inspect/data/store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late Directory temp;
  late InspectStore store;
  late EvidenceSigner signer;
  var counter = 0;

  File photo([String? content]) =>
      File(p.join(temp.path, 'in_${counter++}.jpg'))
        ..writeAsStringSync(content ?? 'photo $counter');

  ChangeReading change({
    ChangeStatus status = ChangeStatus.ok,
    List<ChangeRegion> regions = const [],
    String? overlay,
  }) => ChangeReading(
    status: status,
    inliers: 100,
    comparedPercent: 90,
    changedPercent: regions.isEmpty ? 0 : 2.5,
    regions: regions,
    processingMillis: 30,
    overlayPath: overlay,
  );

  ChangeRegion region() => ChangeRegion(
    x: 0.4,
    y: 0.5,
    width: 0.1,
    height: 0.08,
    areaPercent: 1.2,
    strength: 0.7,
  );

  setUp(() async {
    temp = Directory.systemTemp.createTempSync('inspect');
    store = await InspectStore.open(
      databasePath: inMemoryDatabasePath,
      root: Directory(p.join(temp.path, 'store')),
      factory: databaseFactoryFfi,
    );
    signer = EvidenceSigner(MemoryKeyStore());
  });

  tearDown(() async {
    await store.close();
    temp.deleteSync(recursive: true);
  });

  Future<(Asset, Viewpoint)> assetWithBaseline() async {
    final asset = await store.createAsset(
      name: ' Van 12 ',
      kind: 'Van',
      viewpoints: ['Front', 'Rear'],
    );
    final views = await store.viewpoints(asset.id);
    final front = await store.setBaseline(views.first, photo('baseline').path);
    return (asset, front);
  }

  test('an asset starts with the standard views and no baselines', () async {
    final asset = await store.createAsset(name: 'Car');
    final views = await store.viewpoints(asset.id);
    expect(views.map((v) => v.name), InspectStore.defaultViewpoints);
    expect(views.any((v) => v.hasBaseline), isFalse);
    expect((await store.assets()).single.baselineCount, 0);
    expect(() => store.createAsset(name: '  '), throwsArgumentError);
  });

  test('a baseline is copied in and hashed; replacing it tidies up', () async {
    final (asset, front) = await assetWithBaseline();
    expect(front.hasBaseline, isTrue);
    expect(front.sha256, hashBytes(utf8.encode('baseline')));
    expect(File(front.photoPath!).existsSync(), isTrue);
    final again = await store.setBaseline(front, photo('newer').path);
    expect(again.sha256, isNot(front.sha256));
    expect(
      File(front.photoPath!).existsSync(),
      isFalse,
      reason: 'unused old file',
    );
    expect(File(again.photoPath!).existsSync(), isTrue);
    expect((await store.assets()).single.baselineCount, 1);
    expect(asset.name, 'Van 12');
  });

  test(
    'suggested findings need a decision before an inspection completes',
    () async {
      final (asset, front) = await assetWithBaseline();
      final inspection = await store.startInspection(
        assetId: asset.id,
        label: 'Check-in',
        inspector: 'Sam',
      );
      final added = await store.addPhoto(
        inspection: inspection,
        view: front,
        sourcePath: photo('after').path,
        takenAt: DateTime(2026, 5, 1, 9),
        change: change(regions: [region(), region()]),
      );
      expect(added.comparison, Comparison.compared);
      expect(added.findings, hasLength(2));
      expect(added.pending, 2);
      expect(added.baselineSha256, front.sha256);

      await expectLater(
        store.complete(inspection.id, signer),
        throwsStateError,
      );
      await store.decide(
        added.findings[0],
        Decision.confirmed,
        note: 'Scratch',
      );
      await store.decide(added.findings[1], Decision.dismissed);
      final done = await store.complete(inspection.id, signer);
      expect(done.isComplete, isTrue);
      expect(done.signature, isNotNull);
      expect(File(done.manifestPath!).existsSync(), isTrue);
    },
  );

  test('a completed inspection verifies, and tampering is caught', () async {
    final (asset, front) = await assetWithBaseline();
    final inspection = await store.startInspection(
      assetId: asset.id,
      label: 'Out',
    );
    final added = await store.addPhoto(
      inspection: inspection,
      view: front,
      sourcePath: photo('clean').path,
      takenAt: DateTime(2026, 5, 1),
      change: change(),
    );
    final done = await store.complete(inspection.id, signer);
    expect((await store.verify(done.id)).ok, isTrue);

    // Edit a photo.
    File(added.path).writeAsStringSync('edited');
    var v = await store.verify(done.id);
    expect(v.ok, isFalse);
    expect(v.changedFiles, hasLength(1));
    expect(v.signatureValid, isTrue, reason: 'manifest itself is untouched');

    // Edit the manifest.
    File(added.path).writeAsStringSync('clean');
    final manifest = File(done.manifestPath!);
    manifest.writeAsStringSync(
      manifest.readAsStringSync().replaceAll('Van 12', 'Van 13'),
    );
    v = await store.verify(done.id);
    expect(v.signatureValid, isFalse);
    expect(v.manifestIntact, isFalse);
  });

  test('completed inspections cannot be edited', () async {
    final (asset, front) = await assetWithBaseline();
    final inspection = await store.startInspection(
      assetId: asset.id,
      label: 'Out',
    );
    final added = await store.addPhoto(
      inspection: inspection,
      view: front,
      sourcePath: photo().path,
      takenAt: DateTime.now(),
      change: change(regions: [region()]),
    );
    await store.decide(added.findings.single, Decision.confirmed);
    final done = await store.complete(inspection.id, signer);
    await expectLater(
      store.decide(added.findings.single, Decision.dismissed),
      throwsStateError,
    );
    await expectLater(store.removePhoto(added), throwsStateError);
    await expectLater(store.setInspectionNotes(done.id, 'x'), throwsStateError);
    await expectLater(
      store.addManualFinding(added, x: 0.1, y: 0.1),
      throwsStateError,
    );
    await expectLater(
      store.addPhoto(
        inspection: done,
        view: front,
        sourcePath: photo().path,
        takenAt: DateTime.now(),
      ),
      throwsStateError,
    );
  });

  test(
    'retaking replaces the photo; manual marks count as confirmed',
    () async {
      final (asset, front) = await assetWithBaseline();
      final inspection = await store.startInspection(
        assetId: asset.id,
        label: 'Out',
      );
      final first = await store.addPhoto(
        inspection: inspection,
        view: front,
        sourcePath: photo('one').path,
        takenAt: DateTime(2026, 1, 1, 10),
        change: change(regions: [region()]),
      );
      final second = await store.addPhoto(
        inspection: inspection,
        view: front,
        sourcePath: photo('two').path,
        takenAt: DateTime(2026, 1, 1, 10, 5),
        change: change(),
      );
      expect(await store.photos(inspection.id), hasLength(1));
      expect(File(first.path).existsSync(), isFalse);
      await store.addManualFinding(second, x: 0.95, y: 0.95, note: ' dent ');
      final marked = (await store.photos(inspection.id)).single;
      expect(marked.confirmed, 1);
      expect(marked.pending, 0);
      final mark = marked.findings.single;
      expect(mark.x + mark.width, lessThanOrEqualTo(1.0 + 1e-9));
      expect(mark.note, 'dent');
      await store.deleteManualFinding(mark);
      expect((await store.photos(inspection.id)).single.findings, isEmpty);
    },
  );

  test('a photo that did not match the baseline is recorded as such', () async {
    final (asset, front) = await assetWithBaseline();
    final inspection = await store.startInspection(
      assetId: asset.id,
      label: 'Out',
    );
    final added = await store.addPhoto(
      inspection: inspection,
      view: front,
      sourcePath: photo().path,
      takenAt: DateTime.now(),
      change: change(status: ChangeStatus.notAligned),
    );
    expect(added.comparison, Comparison.notAligned);
    expect(added.findings, isEmpty);
    expect(added.changedPercent, isNull);
  });

  test('a changed baseline does not touch earlier inspections', () async {
    final (asset, front) = await assetWithBaseline();
    final inspection = await store.startInspection(
      assetId: asset.id,
      label: 'Out',
    );
    await store.addPhoto(
      inspection: inspection,
      view: front,
      sourcePath: photo().path,
      takenAt: DateTime.now(),
      change: change(),
    );
    final done = await store.complete(inspection.id, signer);
    await store.setBaseline(front, photo('brand new baseline').path);
    expect(File(front.photoPath!).existsSync(), isTrue, reason: 'still cited');
    expect((await store.verify(done.id)).ok, isTrue);
  });

  test('deleting an asset removes its rows and files', () async {
    final (asset, front) = await assetWithBaseline();
    await store.deleteAsset(asset.id);
    expect(await store.assets(), isEmpty);
    expect(File(front.photoPath!).existsSync(), isFalse);
  });

  test('deleting everything leaves nothing', () async {
    await assetWithBaseline();
    await store.putSetting('inspector', 'Sam');
    await store.deleteEverything();
    expect(await store.assets(), isEmpty);
    expect(await store.setting('inspector'), isNull);
    expect(Directory(p.join(store.root.path, 'assets')).existsSync(), isFalse);
  });

  test('the signing key persists and signatures verify', () async {
    final keys = MemoryKeyStore();
    final a = EvidenceSigner(keys);
    final b = EvidenceSigner(keys);
    expect(await a.publicKey(), await b.publicKey());
    final bytes = canonicalJson({
      'b': 1,
      'a': [2, 1],
    });
    expect(utf8.decode(bytes), '{"a":[2,1],"b":1}');
    final signed = await a.sign(bytes);
    expect(
      await EvidenceSigner.verify(bytes, signed.signature, signed.publicKey),
      isTrue,
    );
    expect(
      await EvidenceSigner.verify(
        canonicalJson({'a': 1}),
        signed.signature,
        signed.publicKey,
      ),
      isFalse,
    );
    expect(
      await EvidenceSigner.verify(bytes, 'not base64!', signed.publicKey),
      isFalse,
    );
  });
}
