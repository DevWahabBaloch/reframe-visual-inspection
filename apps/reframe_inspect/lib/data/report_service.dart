import 'dart:io';

import 'package:path/path.dart' as p;

import 'models.dart';
import 'report.dart';
import 'services.dart';

/// Builds and saves the PDF for a completed inspection. Returns its path.
Future<String> makeReport(Services services, int inspectionId) async {
  final store = services.store;
  final inspection = await store.inspection(inspectionId);
  if (inspection == null || !inspection.isComplete) {
    throw StateError('Only completed inspections have a report');
  }
  final asset = (await store.asset(inspection.assetId))!;
  final photos = await store.photos(inspectionId);
  final verification = await store.verify(inspectionId);
  final baselines = <int, String>{};
  for (final photo in photos) {
    final hash = photo.baselineSha256;
    if (hash == null) {
      continue;
    }
    // Baselines are stored by hash, so the cited one is found by name.
    final dir = Directory(
      p.join(store.assetDirectory(asset.id).path, 'baselines'),
    );
    if (!dir.existsSync()) continue;
    for (final f in dir.listSync().whereType<File>()) {
      if (p.basenameWithoutExtension(f.path) == hash) {
        baselines[photo.id] = f.path;
      }
    }
  }
  final bytes = await buildReport(
    ReportData(
      asset: asset,
      inspection: inspection,
      photos: photos,
      baselines: baselines,
      verified: verification.ok,
    ),
    prepare: services.prepare,
  );
  final file = File(
    p.join(
      store.inspectionDirectory(asset.id, inspection.id).path,
      'report.pdf',
    ),
  );
  await file.writeAsBytes(bytes, flush: true);
  await store.setReport(inspectionId, file.path);
  return file.path;
}

/// Shares the report, making it first if it is missing.
Future<void> shareReport(
  Services services,
  Inspection inspection,
  String assetName,
) async {
  var path = inspection.reportPath;
  if (path == null || !File(path).existsSync()) {
    path = await makeReport(services, inspection.id);
  }
  await services.share(path, '$assetName - ${inspection.label}');
}
