import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:reframe_camera/reframe_camera.dart';
import 'package:sqflite/sqflite.dart';

import 'models.dart';

/// Plants and their photos: rows in SQLite, image files in app storage.
///
/// Photos are copied into the store, so deleting the camera's own copy cannot
/// lose them. Changing the schema needs a new version and an upgrade step.
class PlantStore {
  PlantStore._(this._db, this.root);

  static const _version = 1;

  final Database _db;

  /// Folder that holds one subfolder of photos per plant.
  final Directory root;

  static Future<PlantStore> open({
    required String databasePath,
    required Directory root,
    DatabaseFactory? factory,
  }) async {
    await root.create(recursive: true);
    final db = await (factory ?? databaseFactory).openDatabase(
      databasePath,
      options: OpenDatabaseOptions(
        version: _version,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE plants (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL,
              created_at INTEGER NOT NULL,
              reference_photo_id INTEGER
            )''');
          await db.execute('''
            CREATE TABLE photos (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              plant_id INTEGER NOT NULL
                REFERENCES plants(id) ON DELETE CASCADE,
              path TEXT NOT NULL,
              taken_at INTEGER NOT NULL,
              width INTEGER NOT NULL,
              height INTEGER NOT NULL,
              status INTEGER,
              change_percent REAL,
              new_percent REAL,
              lost_percent REAL,
              green_percent REAL,
              change_image_path TEXT
            )''');
          await db.execute(
            'CREATE INDEX photos_by_plant ON photos(plant_id, taken_at)',
          );
        },
      ),
    );
    return PlantStore._(db, root);
  }

  Future<void> close() => _db.close();

  /// Where a new file for [plantId] should be written.
  Directory plantDirectory(int plantId) =>
      Directory(p.join(root.path, '$plantId'));

  /// Creates a plant whose reference is the photo at [photoPath].
  Future<Plant> createPlant({
    required String name,
    required String photoPath,
    required int width,
    required int height,
    DateTime? now,
  }) async {
    final time = now ?? DateTime.now();
    final plantId = await _db.insert('plants', {
      'name': name.trim(),
      'created_at': time.millisecondsSinceEpoch,
    });
    try {
      final photo = await addPhoto(
        plantId: plantId,
        sourcePath: photoPath,
        width: width,
        height: height,
        takenAt: time,
      );
      await _db.update(
        'plants',
        {'reference_photo_id': photo.id},
        where: 'id = ?',
        whereArgs: [plantId],
      );
      return Plant(
        id: plantId,
        name: name.trim(),
        createdAt: time,
        referencePhotoId: photo.id,
      );
    } catch (_) {
      await deletePlant(plantId);
      rethrow;
    }
  }

  /// Copies the file in, then records it. [growth] is the measurement against
  /// the plant's reference, if one was made.
  Future<PlantPhoto> addPhoto({
    required int plantId,
    required String sourcePath,
    required int width,
    required int height,
    required DateTime takenAt,
    GrowthReading? growth,
  }) async {
    final directory = plantDirectory(plantId)..createSync(recursive: true);
    final target = File(
      p.join(
        directory.path,
        '${takenAt.millisecondsSinceEpoch}${p.extension(sourcePath)}',
      ),
    );
    await File(sourcePath).copy(target.path);
    try {
      final id = await _db.insert('photos', {
        'plant_id': plantId,
        'path': p.relative(target.path, from: root.path),
        'taken_at': takenAt.millisecondsSinceEpoch,
        'width': width,
        'height': height,
        'status': growth?.status.index,
        'change_percent': growth?.changePercent,
        'new_percent': growth?.newPercent,
        'lost_percent': growth?.lostPercent,
        'green_percent': growth?.currentGreenPercent,
        'change_image_path': growth?.changeImagePath == null
            ? null
            : p.relative(growth!.changeImagePath!, from: root.path),
      });
      return (await photos(plantId)).firstWhere((photo) => photo.id == id);
    } catch (_) {
      await target.delete();
      rethrow;
    }
  }

  Future<PlantPhoto> _photo(Map<String, Object?> row) async {
    String absolute(Object? relative) => p.join(root.path, relative! as String);
    final status = row['status'] as int?;
    return PlantPhoto(
      id: row['id']! as int,
      plantId: row['plant_id']! as int,
      path: absolute(row['path']),
      takenAt: DateTime.fromMillisecondsSinceEpoch(row['taken_at']! as int),
      width: row['width']! as int,
      height: row['height']! as int,
      status: status == null ? null : GrowthStatus.values[status],
      changePercent: row['change_percent'] as double?,
      newPercent: row['new_percent'] as double?,
      lostPercent: row['lost_percent'] as double?,
      greenPercent: row['green_percent'] as double?,
      changeImagePath: row['change_image_path'] == null
          ? null
          : absolute(row['change_image_path']),
    );
  }

  /// Oldest first.
  Future<List<PlantPhoto>> photos(int plantId) async {
    final rows = await _db.query(
      'photos',
      where: 'plant_id = ?',
      whereArgs: [plantId],
      orderBy: 'taken_at ASC, id ASC',
    );
    return [for (final row in rows) await _photo(row)];
  }

  Plant _plant(Map<String, Object?> row) => Plant(
    id: row['id']! as int,
    name: row['name']! as String,
    createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
    referencePhotoId: row['reference_photo_id']! as int,
  );

  Future<Plant?> plant(int id) async {
    final rows = await _db.query('plants', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : _plant(rows.single);
  }

  /// The plant's reference photo.
  Future<PlantPhoto> reference(Plant plant) async {
    final rows = await _db.query(
      'photos',
      where: 'id = ?',
      whereArgs: [plant.referencePhotoId],
    );
    return _photo(rows.single);
  }

  /// Most recently photographed first.
  Future<List<PlantSummary>> summaries() async {
    final rows = await _db.query('plants');
    final result = <PlantSummary>[];
    for (final row in rows) {
      final plant = _plant(row);
      final all = await photos(plant.id);
      if (all.isEmpty) continue;
      result.add(
        PlantSummary(plant: plant, photoCount: all.length, latest: all.last),
      );
    }
    result.sort((a, b) => b.latest.takenAt.compareTo(a.latest.takenAt));
    return result;
  }

  Future<void> rename(int plantId, String name) => _db.update(
    'plants',
    {'name': name.trim()},
    where: 'id = ?',
    whereArgs: [plantId],
  );

  /// Removes a photo and its files. The reference cannot be removed.
  Future<void> deletePhoto(PlantPhoto photo) async {
    final plant = await this.plant(photo.plantId);
    if (plant?.referencePhotoId == photo.id) {
      throw StateError('The reference photo cannot be deleted');
    }
    await _db.delete('photos', where: 'id = ?', whereArgs: [photo.id]);
    for (final path in [photo.path, photo.changeImagePath]) {
      if (path != null && File(path).existsSync()) File(path).deleteSync();
    }
  }

  Future<void> deletePlant(int plantId) async {
    await _db.delete('plants', where: 'id = ?', whereArgs: [plantId]);
    final directory = plantDirectory(plantId);
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  }
}
