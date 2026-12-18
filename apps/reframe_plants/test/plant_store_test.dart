import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:reframe_camera/reframe_camera.dart';
import 'package:reframe_plants/data/plant_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late Directory temp;
  late PlantStore store;

  File photo(String name) =>
      File(p.join(temp.path, name))..writeAsBytesSync([1, 2, 3]);

  GrowthReading growth(double change, {String? image}) => GrowthReading(
    status: GrowthStatus.ok,
    referenceGreenPercent: 5,
    currentGreenPercent: 5 * (1 + change / 100),
    changePercent: change,
    newPercent: 1,
    lostPercent: 0,
    comparedPercent: 90,
    inliers: 100,
    processingMillis: 30,
    changeImagePath: image,
  );

  setUp(() async {
    temp = Directory.systemTemp.createTempSync('plants');
    store = await PlantStore.open(
      databasePath: inMemoryDatabasePath,
      root: Directory(p.join(temp.path, 'store')),
      factory: databaseFactoryFfi,
    );
  });

  tearDown(() async {
    await store.close();
    temp.deleteSync(recursive: true);
  });

  test('a plant starts with its reference photo', () async {
    final plant = await store.createPlant(
      name: '  Monstera ',
      photoPath: photo('a.jpg').path,
      width: 3000,
      height: 4000,
    );
    expect(plant.name, 'Monstera');
    final reference = await store.reference(plant);
    expect(reference.id, plant.referencePhotoId);
    expect(File(reference.path).existsSync(), isTrue);
    expect(reference.measured, isFalse);
  });

  test(
    'photos are copied in and listed oldest first with measurements',
    () async {
      final plant = await store.createPlant(
        name: 'Basil',
        photoPath: photo('a.jpg').path,
        width: 1,
        height: 1,
        now: DateTime(2026, 1, 1),
      );
      final later = DateTime(2026, 1, 8);
      final overlay = File(p.join(store.plantDirectory(plant.id).path, 'c.png'))
        ..writeAsBytesSync([9]);
      await store.addPhoto(
        plantId: plant.id,
        sourcePath: photo('b.jpg').path,
        width: 1,
        height: 1,
        takenAt: later,
        growth: growth(12.5, image: overlay.path),
      );
      final all = await store.photos(plant.id);
      expect(all.map((e) => e.takenAt), [DateTime(2026, 1, 1), later]);
      expect(all.last.changePercent, 12.5);
      expect(all.last.measured, isTrue);
      expect(File(all.last.changeImagePath!).existsSync(), isTrue);
      photo('b.jpg').deleteSync();
      expect(File(all.last.path).existsSync(), isTrue, reason: 'own copy');
    },
  );

  test('summaries show the most recently photographed plant first', () async {
    final a = await store.createPlant(
      name: 'A',
      photoPath: photo('a.jpg').path,
      width: 1,
      height: 1,
      now: DateTime(2026, 1, 1),
    );
    await store.createPlant(
      name: 'B',
      photoPath: photo('b.jpg').path,
      width: 1,
      height: 1,
      now: DateTime(2026, 1, 2),
    );
    await store.addPhoto(
      plantId: a.id,
      sourcePath: photo('c.jpg').path,
      width: 1,
      height: 1,
      takenAt: DateTime(2026, 1, 3),
    );
    final summaries = await store.summaries();
    expect(summaries.map((s) => s.plant.name), ['A', 'B']);
    expect(summaries.first.photoCount, 2);
  });

  test('the reference cannot be deleted, other photos can', () async {
    final plant = await store.createPlant(
      name: 'Fern',
      photoPath: photo('a.jpg').path,
      width: 1,
      height: 1,
    );
    final extra = await store.addPhoto(
      plantId: plant.id,
      sourcePath: photo('b.jpg').path,
      width: 1,
      height: 1,
      takenAt: DateTime.now().add(const Duration(days: 1)),
    );
    await expectLater(
      store.deletePhoto(await store.reference(plant)),
      throwsStateError,
    );
    await store.deletePhoto(extra);
    expect(File(extra.path).existsSync(), isFalse);
    expect(await store.photos(plant.id), hasLength(1));
  });

  test('deleting a plant removes its rows and files', () async {
    final plant = await store.createPlant(
      name: 'Cactus',
      photoPath: photo('a.jpg').path,
      width: 1,
      height: 1,
    );
    final reference = await store.reference(plant);
    await store.deletePlant(plant.id);
    expect(await store.plant(plant.id), isNull);
    expect(await store.summaries(), isEmpty);
    expect(File(reference.path).existsSync(), isFalse);
  });

  test('a missing source file leaves nothing behind', () async {
    await expectLater(
      store.createPlant(
        name: 'Ghost',
        photoPath: p.join(temp.path, 'missing.jpg'),
        width: 1,
        height: 1,
      ),
      throwsA(anything),
    );
    expect(await store.summaries(), isEmpty);
  });

  test('renaming keeps the plant', () async {
    final plant = await store.createPlant(
      name: 'Old',
      photoPath: photo('a.jpg').path,
      width: 1,
      height: 1,
    );
    await store.rename(plant.id, ' New ');
    expect((await store.plant(plant.id))!.name, 'New');
  });
}
