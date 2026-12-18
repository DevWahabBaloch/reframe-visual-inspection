import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:reframe_inspect/data/models.dart';
import 'package:reframe_inspect/data/report.dart';

Uint8List jpeg(int w, int h) {
  final image = img.Image(width: w, height: h);
  img.fill(image, color: img.ColorRgb8(90, 120, 160));
  return Uint8List.fromList(img.encodeJpg(image));
}

void main() {
  test('latin() replaces what the built-in fonts cannot print', () {
    expect(latin('Zoë Ünal'), 'Zoë Ünal');
    expect(latin('山田 Ltd'), '?? Ltd');
  });

  test(
    'builds a PDF with a page per photo, marks, and the evidence page',
    () async {
      final temp = Directory.systemTemp.createTempSync('report');
      addTearDown(() => temp.deleteSync(recursive: true));
      final file = File(p.join(temp.path, 'a.jpg'))
        ..writeAsBytesSync(jpeg(80, 60));
      final inspection = Inspection(
        id: 1,
        assetId: 1,
        label: 'Check-in',
        inspector: 'Sam Ünal',
        startedAt: DateTime(2026, 5, 1, 9),
        completedAt: DateTime(2026, 5, 1, 9, 20),
        status: InspectionStatus.complete,
        notes: 'Returned 2 hours late.',
        manifestSha256: 'ab' * 32,
        signature: 'c2ln',
        publicKey: 'cHVibGljLWtleS1ieXRlcw==',
      );
      InspectionPhoto photo(int id, String view, List<Finding> findings) =>
          InspectionPhoto(
            id: id,
            inspectionId: 1,
            viewpointId: id,
            viewpointName: view,
            path: file.path,
            sha256: 'cd' * 32,
            baselineSha256: 'ef' * 32,
            takenAt: DateTime(2026, 5, 1, 9, 5),
            comparison: Comparison.compared,
            changedPercent: 1.5,
            overlayPath: null,
            findings: findings,
          );
      final mark = Finding(
        id: 1,
        photoId: 1,
        x: 0.2,
        y: 0.3,
        width: 0.2,
        height: 0.1,
        strength: 0.8,
        source: FindingSource.suggested,
        decision: Decision.confirmed,
        note: 'Scratch on door',
        createdAt: DateTime(2026, 5, 1),
      );
      final data = ReportData(
        asset: Asset(
          id: 1,
          name: 'Van 12',
          kind: 'Van',
          notes: '',
          createdAt: DateTime(2026),
        ),
        inspection: inspection,
        photos: [
          photo(1, 'Front', [mark]),
          photo(2, 'Rear', const []),
        ],
        baselines: {1: file.path},
        verified: true,
      );

      final bytes = await buildReport(
        data,
        prepare: (path, max) async => jpeg(80, 60),
      );
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      // Cover + 2 photo pages + evidence page.
      final pages = RegExp(
        r'/Type\s*/Page\b',
      ).allMatches(String.fromCharCodes(bytes));
      expect(pages.length, 4);
      expect(bytes.length, greaterThan(2000));

      // An unreadable photo still produces a report, and says so.
      final broken = await buildReport(
        data,
        prepare: (path, max) async => null,
      );
      expect(String.fromCharCodes(broken.take(5)), '%PDF-');

      // Unverified evidence is flagged on the evidence page.
      final warned = await buildReport(
        ReportData(
          asset: data.asset,
          inspection: inspection,
          photos: data.photos,
          baselines: const {},
          verified: false,
        ),
        prepare: (path, max) async => jpeg(80, 60),
      );
      expect(String.fromCharCodes(warned.take(5)), '%PDF-');
    },
  );
}
