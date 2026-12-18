import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:reframe_camera/reframe_camera.dart';
import 'package:sqflite/sqflite.dart';

import 'evidence.dart';
import 'models.dart';

/// What `verify` found when it checked a completed inspection.
class Verification {
  const Verification({
    required this.signatureValid,
    required this.manifestIntact,
    required this.changedFiles,
    required this.missingFiles,
  });

  final bool signatureValid;

  /// The manifest file still hashes to the value recorded at signing.
  final bool manifestIntact;
  final List<String> changedFiles;
  final List<String> missingFiles;

  bool get ok =>
      signatureValid &&
      manifestIntact &&
      changedFiles.isEmpty &&
      missingFiles.isEmpty;
}

/// Assets, baselines, inspections and findings: rows in SQLite, photos and
/// signed manifests as files under [root]. Completed inspections cannot be
/// edited. Changing the schema needs a new version and an upgrade step.
class InspectStore {
  InspectStore._(this._db, this.root);

  static const _version = 1;
  static const defaultViewpoints = [
    'Front',
    'Front left',
    'Left side',
    'Rear left',
    'Rear',
    'Rear right',
    'Right side',
    'Front right',
  ];

  final Database _db;
  final Directory root;

  static Future<InspectStore> open({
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
          await db.execute(
            'CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
          await db.execute('''
            CREATE TABLE assets (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL,
              kind TEXT NOT NULL,
              notes TEXT NOT NULL,
              created_at INTEGER NOT NULL
            )''');
          await db.execute('''
            CREATE TABLE viewpoints (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              asset_id INTEGER NOT NULL REFERENCES assets(id) ON DELETE CASCADE,
              name TEXT NOT NULL,
              position INTEGER NOT NULL,
              photo_path TEXT,
              sha256 TEXT,
              captured_at INTEGER
            )''');
          await db.execute('''
            CREATE TABLE inspections (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              asset_id INTEGER NOT NULL REFERENCES assets(id) ON DELETE CASCADE,
              label TEXT NOT NULL,
              inspector TEXT NOT NULL,
              started_at INTEGER NOT NULL,
              completed_at INTEGER,
              status INTEGER NOT NULL,
              notes TEXT NOT NULL,
              manifest_path TEXT,
              manifest_sha256 TEXT,
              signature TEXT,
              public_key TEXT,
              report_path TEXT
            )''');
          await db.execute('''
            CREATE TABLE inspection_photos (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              inspection_id INTEGER NOT NULL
                REFERENCES inspections(id) ON DELETE CASCADE,
              viewpoint_id INTEGER REFERENCES viewpoints(id) ON DELETE SET NULL,
              viewpoint_name TEXT NOT NULL,
              path TEXT NOT NULL,
              sha256 TEXT NOT NULL,
              baseline_sha256 TEXT,
              baseline_path TEXT,
              taken_at INTEGER NOT NULL,
              comparison INTEGER NOT NULL,
              changed_percent REAL,
              overlay_path TEXT
            )''');
          await db.execute('''
            CREATE TABLE findings (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              photo_id INTEGER NOT NULL
                REFERENCES inspection_photos(id) ON DELETE CASCADE,
              x REAL NOT NULL, y REAL NOT NULL,
              width REAL NOT NULL, height REAL NOT NULL,
              strength REAL NOT NULL,
              source INTEGER NOT NULL,
              decision INTEGER NOT NULL,
              note TEXT NOT NULL,
              created_at INTEGER NOT NULL
            )''');
          await db.execute(
            'CREATE INDEX photos_by_inspection ON inspection_photos(inspection_id)',
          );
          await db.execute(
            'CREATE INDEX findings_by_photo ON findings(photo_id)',
          );
        },
      ),
    );
    return InspectStore._(db, root);
  }

  Future<void> close() => _db.close();

  String _abs(String relative) => p.join(root.path, relative);
  String _rel(String absolute) => p.relative(absolute, from: root.path);

  // Settings -----------------------------------------------------------------

  Future<String?> setting(String key) async {
    final rows = await _db.query(
      'settings',
      where: 'key = ?',
      whereArgs: [key],
    );
    return rows.isEmpty ? null : rows.single['value']! as String;
  }

  Future<void> putSetting(String key, String value) => _db.insert('settings', {
    'key': key,
    'value': value,
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  // Assets and viewpoints ----------------------------------------------------

  Directory assetDirectory(int assetId) =>
      Directory(p.join(root.path, 'assets', '$assetId'));

  Directory inspectionDirectory(int assetId, int inspectionId) => Directory(
    p.join(assetDirectory(assetId).path, 'inspections', '$inspectionId'),
  );

  Asset _asset(Map<String, Object?> r) => Asset(
    id: r['id']! as int,
    name: r['name']! as String,
    kind: r['kind']! as String,
    notes: r['notes']! as String,
    createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at']! as int),
  );

  Future<Asset> createAsset({
    required String name,
    String kind = '',
    String notes = '',
    List<String> viewpoints = defaultViewpoints,
    DateTime? now,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('An asset needs a name');
    final id = await _db.transaction((txn) async {
      final id = await txn.insert('assets', {
        'name': trimmed,
        'kind': kind.trim(),
        'notes': notes.trim(),
        'created_at': (now ?? DateTime.now()).millisecondsSinceEpoch,
      });
      for (final (i, view) in viewpoints.indexed) {
        await txn.insert('viewpoints', {
          'asset_id': id,
          'name': view.trim(),
          'position': i,
        });
      }
      return id;
    });
    return (await asset(id))!;
  }

  Future<Asset?> asset(int id) async {
    final rows = await _db.query('assets', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : _asset(rows.single);
  }

  Future<void> updateAsset(
    int id, {
    String? name,
    String? kind,
    String? notes,
  }) async {
    final values = <String, Object?>{
      if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
      if (kind != null) 'kind': kind.trim(),
      if (notes != null) 'notes': notes.trim(),
    };
    if (values.isEmpty) return;
    await _db.update('assets', values, where: 'id = ?', whereArgs: [id]);
  }

  /// Newest activity first.
  Future<List<AssetSummary>> assets() async {
    final rows = await _db.query('assets');
    final result = <AssetSummary>[];
    for (final row in rows) {
      final asset = _asset(row);
      final views = await viewpoints(asset.id);
      final inspections = await _db.query(
        'inspections',
        where: 'asset_id = ?',
        whereArgs: [asset.id],
        orderBy: 'started_at DESC',
      );
      final withPhoto = views.where((v) => v.hasBaseline).toList();
      result.add(
        AssetSummary(
          asset: asset,
          viewpoints: views.length,
          baselineCount: withPhoto.length,
          inspectionCount: inspections.length,
          lastInspection: inspections.isEmpty
              ? null
              : DateTime.fromMillisecondsSinceEpoch(
                  inspections.first['started_at']! as int,
                ),
          coverPath: withPhoto.isEmpty ? null : withPhoto.first.photoPath,
        ),
      );
    }
    result.sort((a, b) {
      final x = a.lastInspection ?? a.asset.createdAt;
      final y = b.lastInspection ?? b.asset.createdAt;
      return y.compareTo(x);
    });
    return result;
  }

  Viewpoint _view(Map<String, Object?> r) => Viewpoint(
    id: r['id']! as int,
    assetId: r['asset_id']! as int,
    name: r['name']! as String,
    position: r['position']! as int,
    photoPath: r['photo_path'] == null
        ? null
        : _abs(r['photo_path']! as String),
    sha256: r['sha256'] as String?,
    capturedAt: r['captured_at'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(r['captured_at']! as int),
  );

  Future<List<Viewpoint>> viewpoints(int assetId) async => [
    for (final r in await _db.query(
      'viewpoints',
      where: 'asset_id = ?',
      whereArgs: [assetId],
      orderBy: 'position ASC, id ASC',
    ))
      _view(r),
  ];

  Future<Viewpoint> addViewpoint(int assetId, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('A view needs a name');
    final existing = await viewpoints(assetId);
    final id = await _db.insert('viewpoints', {
      'asset_id': assetId,
      'name': trimmed,
      'position': existing.length,
    });
    return (await viewpoints(assetId)).firstWhere((v) => v.id == id);
  }

  Future<void> renameViewpoint(int id, String name) async {
    if (name.trim().isEmpty) return;
    await _db.update(
      'viewpoints',
      {'name': name.trim()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteViewpoint(Viewpoint view) async {
    await _db.delete('viewpoints', where: 'id = ?', whereArgs: [view.id]);
    await _dropBaselineFile(view.photoPath, view.sha256);
  }

  /// Copies [sourcePath] in as this view's baseline. Earlier inspections keep
  /// the baseline they used.
  Future<Viewpoint> setBaseline(
    Viewpoint view,
    String sourcePath, {
    DateTime? takenAt,
  }) async {
    final source = File(sourcePath);
    final hash = await hashFile(source);
    final directory = Directory(
      p.join(assetDirectory(view.assetId).path, 'baselines'),
    )..createSync(recursive: true);
    final target = File(
      p.join(directory.path, '$hash${p.extension(sourcePath)}'),
    );
    if (!target.existsSync()) await source.copy(target.path);
    final old = (view.photoPath, view.sha256);
    await _db.update(
      'viewpoints',
      {
        'photo_path': _rel(target.path),
        'sha256': hash,
        'captured_at': (takenAt ?? DateTime.now()).millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [view.id],
    );
    if (old.$2 != hash) await _dropBaselineFile(old.$1, old.$2);
    return (await viewpoints(view.assetId)).firstWhere((v) => v.id == view.id);
  }

  /// Deletes a baseline file unless a view or an inspection still uses it.
  Future<void> _dropBaselineFile(String? path, String? hash) async {
    if (path == null || hash == null) return;
    final used = await _db.query(
      'viewpoints',
      where: 'sha256 = ?',
      whereArgs: [hash],
    );
    final cited = await _db.query(
      'inspection_photos',
      where: 'baseline_sha256 = ?',
      whereArgs: [hash],
    );
    if (used.isEmpty && cited.isEmpty && File(path).existsSync()) {
      File(path).deleteSync();
    }
  }

  Future<void> deleteAsset(int id) async {
    await _db.delete('assets', where: 'id = ?', whereArgs: [id]);
    final dir = assetDirectory(id);
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  }

  // Inspections --------------------------------------------------------------

  Inspection _inspection(Map<String, Object?> r) => Inspection(
    id: r['id']! as int,
    assetId: r['asset_id']! as int,
    label: r['label']! as String,
    inspector: r['inspector']! as String,
    startedAt: DateTime.fromMillisecondsSinceEpoch(r['started_at']! as int),
    status: InspectionStatus.values[r['status']! as int],
    notes: r['notes']! as String,
    completedAt: r['completed_at'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(r['completed_at']! as int),
    manifestPath: r['manifest_path'] == null
        ? null
        : _abs(r['manifest_path']! as String),
    manifestSha256: r['manifest_sha256'] as String?,
    signature: r['signature'] as String?,
    publicKey: r['public_key'] as String?,
    reportPath: r['report_path'] == null
        ? null
        : _abs(r['report_path']! as String),
  );

  Future<Inspection> startInspection({
    required int assetId,
    required String label,
    String inspector = '',
    DateTime? now,
  }) async {
    final id = await _db.insert('inspections', {
      'asset_id': assetId,
      'label': label.trim().isEmpty ? 'Inspection' : label.trim(),
      'inspector': inspector.trim(),
      'started_at': (now ?? DateTime.now()).millisecondsSinceEpoch,
      'status': InspectionStatus.open.index,
      'notes': '',
    });
    return (await inspection(id))!;
  }

  Future<Inspection?> inspection(int id) async {
    final rows = await _db.query(
      'inspections',
      where: 'id = ?',
      whereArgs: [id],
    );
    return rows.isEmpty ? null : _inspection(rows.single);
  }

  /// Newest first.
  Future<List<Inspection>> inspections(int assetId) async => [
    for (final r in await _db.query(
      'inspections',
      where: 'asset_id = ?',
      whereArgs: [assetId],
      orderBy: 'started_at DESC, id DESC',
    ))
      _inspection(r),
  ];

  Future<Inspection> _open(int id) async {
    final i = await inspection(id);
    if (i == null) throw StateError('No such inspection');
    if (i.isComplete) {
      throw StateError('A completed inspection cannot be changed');
    }
    return i;
  }

  Future<void> setInspectionNotes(int id, String notes) async {
    await _open(id);
    await _db.update(
      'inspections',
      {'notes': notes.trim()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Photos for one inspection, in the order of the asset's views.
  Future<List<InspectionPhoto>> photos(int inspectionId) async {
    final rows = await _db.rawQuery(
      '''SELECT ip.*, COALESCE(v.position, 9999) AS pos
         FROM inspection_photos ip LEFT JOIN viewpoints v ON v.id = ip.viewpoint_id
         WHERE ip.inspection_id = ? ORDER BY pos ASC, ip.id ASC''',
      [inspectionId],
    );
    final result = <InspectionPhoto>[];
    for (final r in rows) {
      final id = r['id']! as int;
      result.add(
        InspectionPhoto(
          id: id,
          inspectionId: inspectionId,
          viewpointId: r['viewpoint_id'] as int?,
          viewpointName: r['viewpoint_name']! as String,
          path: _abs(r['path']! as String),
          sha256: r['sha256']! as String,
          baselineSha256: r['baseline_sha256'] as String?,
          takenAt: DateTime.fromMillisecondsSinceEpoch(r['taken_at']! as int),
          comparison: Comparison.values[r['comparison']! as int],
          changedPercent: r['changed_percent'] as double?,
          overlayPath: r['overlay_path'] == null
              ? null
              : _abs(r['overlay_path']! as String),
          findings: await findings(id),
        ),
      );
    }
    return result;
  }

  Future<List<Finding>> findings(int photoId) async => [
    for (final r in await _db.query(
      'findings',
      where: 'photo_id = ?',
      whereArgs: [photoId],
      orderBy: 'id ASC',
    ))
      Finding(
        id: r['id']! as int,
        photoId: photoId,
        x: r['x']! as double,
        y: r['y']! as double,
        width: r['width']! as double,
        height: r['height']! as double,
        strength: r['strength']! as double,
        source: FindingSource.values[r['source']! as int],
        decision: Decision.values[r['decision']! as int],
        note: r['note']! as String,
        createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at']! as int),
      ),
  ];

  /// Adds the photo for [view] to an open inspection, replacing an earlier one
  /// for the same view. [change] (the comparison with the baseline) turns into
  /// suggested findings awaiting a decision.
  Future<InspectionPhoto> addPhoto({
    required Inspection inspection,
    required Viewpoint view,
    required String sourcePath,
    required DateTime takenAt,
    ChangeReading? change,
    bool compared = true,
  }) async {
    await _open(inspection.id);
    final hash = await hashFile(File(sourcePath));
    final directory = inspectionDirectory(inspection.assetId, inspection.id)
      ..createSync(recursive: true);
    final stamp = takenAt.millisecondsSinceEpoch;
    final target = File(
      p.join(directory.path, '${view.id}_$stamp${p.extension(sourcePath)}'),
    );
    await File(sourcePath).copy(target.path);

    String? overlay;
    if (change?.overlayPath != null &&
        File(change!.overlayPath!).existsSync()) {
      final moved = File(
        p.join(directory.path, '${view.id}_${stamp}_change.png'),
      );
      await File(change.overlayPath!).copy(moved.path);
      File(change.overlayPath!).deleteSync();
      overlay = moved.path;
    }

    final comparison = change == null
        ? (compared ? Comparison.failed : Comparison.none)
        : change.status == ChangeStatus.ok
        ? Comparison.compared
        : change.status == ChangeStatus.notAligned
        ? Comparison.notAligned
        : Comparison.failed;

    final previous = await _db.query(
      'inspection_photos',
      where: 'inspection_id = ? AND viewpoint_id = ?',
      whereArgs: [inspection.id, view.id],
    );
    final id = await _db.transaction((txn) async {
      for (final old in previous) {
        await txn.delete(
          'inspection_photos',
          where: 'id = ?',
          whereArgs: [old['id']],
        );
      }
      final id = await txn.insert('inspection_photos', {
        'inspection_id': inspection.id,
        'viewpoint_id': view.id,
        'viewpoint_name': view.name,
        'path': _rel(target.path),
        'sha256': hash,
        'baseline_sha256': view.sha256,
        'baseline_path': view.photoPath == null ? null : _rel(view.photoPath!),
        'taken_at': stamp,
        'comparison': comparison.index,
        'changed_percent': comparison == Comparison.compared
            ? change!.changedPercent
            : null,
        'overlay_path': overlay == null ? null : _rel(overlay),
      });
      if (comparison == Comparison.compared) {
        for (final region in change!.regions) {
          await txn.insert('findings', {
            'photo_id': id,
            'x': region.x,
            'y': region.y,
            'width': region.width,
            'height': region.height,
            'strength': region.strength,
            'source': FindingSource.suggested.index,
            'decision': Decision.pending.index,
            'note': '',
            'created_at': stamp,
          });
        }
      }
      return id;
    });
    for (final old in previous) {
      for (final key in ['path', 'overlay_path']) {
        final f = old[key];
        if (f != null && File(_abs(f as String)).existsSync()) {
          File(_abs(f)).deleteSync();
        }
      }
    }
    return (await photos(inspection.id)).firstWhere((x) => x.id == id);
  }

  Future<void> removePhoto(InspectionPhoto photo) async {
    await _open(photo.inspectionId);
    await _db.delete(
      'inspection_photos',
      where: 'id = ?',
      whereArgs: [photo.id],
    );
    for (final f in [photo.path, photo.overlayPath]) {
      if (f != null && File(f).existsSync()) File(f).deleteSync();
    }
  }

  Future<int> _inspectionOfPhoto(int photoId) async {
    final r = await _db.query(
      'inspection_photos',
      columns: ['inspection_id'],
      where: 'id = ?',
      whereArgs: [photoId],
    );
    if (r.isEmpty) throw StateError('No such photo');
    return r.single['inspection_id']! as int;
  }

  Future<void> decide(
    Finding finding,
    Decision decision, {
    String? note,
  }) async {
    await _open(await _inspectionOfPhoto(finding.photoId));
    await _db.update(
      'findings',
      {'decision': decision.index, if (note != null) 'note': note.trim()},
      where: 'id = ?',
      whereArgs: [finding.id],
    );
  }

  /// A mark the inspector adds by hand; it counts as confirmed.
  Future<void> addManualFinding(
    InspectionPhoto photo, {
    required double x,
    required double y,
    double width = 0.12,
    double height = 0.12,
    String note = '',
    DateTime? now,
  }) async {
    await _open(photo.inspectionId);
    await _db.insert('findings', {
      'photo_id': photo.id,
      'x': x.clamp(0.0, 1 - width),
      'y': y.clamp(0.0, 1 - height),
      'width': width,
      'height': height,
      'strength': 1.0,
      'source': FindingSource.manual.index,
      'decision': Decision.confirmed.index,
      'note': note.trim(),
      'created_at': (now ?? DateTime.now()).millisecondsSinceEpoch,
    });
  }

  Future<void> deleteManualFinding(Finding finding) async {
    if (finding.source != FindingSource.manual) {
      throw StateError('Only marks you added can be deleted; dismiss the rest');
    }
    await _open(await _inspectionOfPhoto(finding.photoId));
    await _db.delete('findings', where: 'id = ?', whereArgs: [finding.id]);
  }

  // Completing and verifying -------------------------------------------------

  Future<Map<String, Object?>> _manifest(Inspection i) async {
    final asset = (await this.asset(i.assetId))!;
    final all = await photos(i.id);
    return {
      'format': 'reframe-inspection/1',
      'asset': {'id': asset.id, 'name': asset.name, 'kind': asset.kind},
      'inspection': {
        'id': i.id,
        'label': i.label,
        'inspector': i.inspector,
        'startedAt': i.startedAt.toUtc().toIso8601String(),
        'completedAt': i.completedAt?.toUtc().toIso8601String(),
        'notes': i.notes,
      },
      'photos': [
        for (final ph in all)
          {
            'file': _rel(ph.path),
            'sha256': ph.sha256,
            'view': ph.viewpointName,
            'takenAt': ph.takenAt.toUtc().toIso8601String(),
            'baselineSha256': ph.baselineSha256,
            'comparison': ph.comparison.name,
            'changedPercent': ph.changedPercent,
            'findings': [
              for (final f in ph.findings)
                {
                  'x': f.x,
                  'y': f.y,
                  'width': f.width,
                  'height': f.height,
                  'source': f.source.name,
                  'decision': f.decision.name,
                  'note': f.note,
                },
            ],
          },
      ],
    };
  }

  /// Signs and locks an inspection. Every suggested finding must have been
  /// confirmed or dismissed by a person first.
  Future<Inspection> complete(
    int inspectionId,
    EvidenceSigner signer, {
    DateTime? now,
  }) async {
    final open = await _open(inspectionId);
    final all = await photos(open.id);
    if (all.isEmpty) throw StateError('Take at least one photo first');
    final pending = all.fold<int>(0, (n, ph) => n + ph.pending);
    if (pending > 0) {
      throw StateError('$pending suggested change(s) still need a decision');
    }
    final done = DateTime.now();
    final finished = Inspection(
      id: open.id,
      assetId: open.assetId,
      label: open.label,
      inspector: open.inspector,
      startedAt: open.startedAt,
      status: InspectionStatus.complete,
      notes: open.notes,
      completedAt: now ?? done,
    );
    final manifest = canonicalJson(await _manifest(finished));
    final signed = await signer.sign(manifest);
    final file = File(
      p.join(inspectionDirectory(open.assetId, open.id).path, 'manifest.json'),
    )..createSync(recursive: true);
    await file.writeAsBytes(manifest);
    await _db.update(
      'inspections',
      {
        'status': InspectionStatus.complete.index,
        'completed_at': finished.completedAt!.millisecondsSinceEpoch,
        'manifest_path': _rel(file.path),
        'manifest_sha256': signed.sha256,
        'signature': signed.signature,
        'public_key': signed.publicKey,
      },
      where: 'id = ?',
      whereArgs: [open.id],
    );
    return (await inspection(open.id))!;
  }

  /// Checks a completed inspection against its signature and its files.
  Future<Verification> verify(int inspectionId) async {
    final i = await inspection(inspectionId);
    if (i == null || !i.isComplete || i.manifestPath == null) {
      throw StateError('Only completed inspections can be verified');
    }
    final file = File(i.manifestPath!);
    final bytes = file.existsSync() ? await file.readAsBytes() : Uint8List(0);
    final intact = bytes.isNotEmpty && hashBytes(bytes) == i.manifestSha256;
    final valid =
        bytes.isNotEmpty &&
        await EvidenceSigner.verify(bytes, i.signature!, i.publicKey!);
    final changed = <String>[];
    final missing = <String>[];
    if (bytes.isNotEmpty) {
      final manifest = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
      for (final ph in manifest['photos']! as List) {
        final entry = ph as Map<String, Object?>;
        final f = File(_abs(entry['file']! as String));
        if (!f.existsSync()) {
          missing.add(entry['file']! as String);
        } else if (await hashFile(f) != entry['sha256']) {
          changed.add(entry['file']! as String);
        }
      }
    }
    return Verification(
      signatureValid: valid,
      manifestIntact: intact,
      changedFiles: changed,
      missingFiles: missing,
    );
  }

  Future<void> setReport(int inspectionId, String path) => _db.update(
    'inspections',
    {'report_path': _rel(path)},
    where: 'id = ?',
    whereArgs: [inspectionId],
  );

  Future<void> deleteInspection(Inspection i) async {
    await _db.delete('inspections', where: 'id = ?', whereArgs: [i.id]);
    final dir = inspectionDirectory(i.assetId, i.id);
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    // Baselines that only this inspection cited can go now.
    final baselines = Directory(
      p.join(assetDirectory(i.assetId).path, 'baselines'),
    );
    if (baselines.existsSync()) {
      for (final f in baselines.listSync().whereType<File>()) {
        await _dropBaselineFile(f.path, p.basenameWithoutExtension(f.path));
      }
    }
  }

  /// Removes everything: rows and files.
  Future<void> deleteEverything() async {
    for (final table in [
      'findings',
      'inspection_photos',
      'inspections',
      'viewpoints',
      'assets',
      'settings',
    ]) {
      await _db.delete(table);
    }
    final assets = Directory(p.join(root.path, 'assets'));
    if (assets.existsSync()) assets.deleteSync(recursive: true);
  }
}
