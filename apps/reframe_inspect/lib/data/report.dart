import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'models.dart';

/// Shrinks a photo for the report so a PDF with many photos stays small.
typedef PhotoPreparer = Future<Uint8List?> Function(String path, int maxSide);

/// Decodes with Flutter's codec (fast, honours orientation) and re-encodes as
/// JPEG. Returns null for a file that cannot be read.
Future<Uint8List?> prepareWithFlutter(String path, int maxSide) async {
  try {
    final bytes = await File(path).readAsBytes();
    final probe = await ui.instantiateImageCodec(bytes);
    final frame = (await probe.getNextFrame()).image;
    final longSide = frame.width > frame.height ? frame.width : frame.height;
    frame.dispose();
    probe.dispose();
    final scale = longSide > maxSide ? maxSide / longSide : 1.0;
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: scale < 1 && frame.width >= frame.height
          ? (frame.width * scale).round()
          : null,
      targetHeight: scale < 1 && frame.height > frame.width
          ? (frame.height * scale).round()
          : null,
    );
    final image = (await codec.getNextFrame()).image;
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final w = image.width, h = image.height;
    image.dispose();
    codec.dispose();
    if (data == null) return null;
    final raw = img.Image.fromBytes(
      width: w,
      height: h,
      bytes: data.buffer,
      numChannels: 4,
    );
    return Uint8List.fromList(img.encodeJpg(raw, quality: 78));
  } catch (_) {
    return null;
  }
}

/// The built-in PDF fonts cover Latin-1 only; anything else would print as a
/// missing glyph, so it becomes "?" instead.
String latin(String text) => String.fromCharCodes(
  text.runes.map((c) => c < 256 && (c >= 32 || c == 10) ? c : 63),
);

String _date(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

class ReportData {
  const ReportData({
    required this.asset,
    required this.inspection,
    required this.photos,
    required this.baselines,
    required this.verified,
  });

  final Asset asset;
  final Inspection inspection;
  final List<InspectionPhoto> photos;

  /// Baseline photo path for each photo id, where the file still exists.
  final Map<int, String> baselines;

  /// Whether the evidence checked out when the report was made.
  final bool verified;
}

/// Builds the PDF for a completed inspection.
Future<Uint8List> buildReport(
  ReportData data, {
  PhotoPreparer prepare = prepareWithFlutter,
}) async {
  final doc = pw.Document(
    title: latin('${data.asset.name} - ${data.inspection.label}'),
    author: latin(data.inspection.inspector),
    creator: 'Reframe',
  );
  final i = data.inspection;
  final confirmed = data.photos.fold<int>(0, (n, x) => n + x.confirmed);
  final dismissed = data.photos.fold<int>(
    0,
    (n, x) =>
        n + x.findings.where((f) => f.decision == Decision.dismissed).length,
  );
  final fingerprint = i.publicKey == null
      ? ''
      : i.publicKey!.substring(0, i.publicKey!.length.clamp(0, 16));

  pw.TextStyle t(double size, {bool bold = false, PdfColor? color}) =>
      pw.TextStyle(
        fontSize: size,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        color: color,
      );
  const grey = PdfColor.fromInt(0xFF555555);
  const amber = PdfColor.fromInt(0xFFFFB000);

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (context) => [
        pw.Text('Inspection report', style: t(11, color: grey)),
        pw.SizedBox(height: 4),
        pw.Text(latin(data.asset.name), style: t(26, bold: true)),
        pw.Text(latin(i.label), style: t(14)),
        pw.SizedBox(height: 16),
        pw.Table(
          columnWidths: {0: const pw.FixedColumnWidth(110)},
          children: [
            for (final row in [
              ('Asset type', data.asset.kind.isEmpty ? '-' : data.asset.kind),
              ('Inspector', i.inspector.isEmpty ? '-' : i.inspector),
              ('Started', _date(i.startedAt)),
              (
                'Completed',
                i.completedAt == null ? '-' : _date(i.completedAt!),
              ),
              ('Photos', '${data.photos.length}'),
              ('Marked areas confirmed', '$confirmed'),
              ('Suggestions dismissed', '$dismissed'),
            ])
              pw.TableRow(
                children: [
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(vertical: 3),
                    child: pw.Text(row.$1, style: t(10, color: grey)),
                  ),
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(vertical: 3),
                    child: pw.Text(latin(row.$2), style: t(10)),
                  ),
                ],
              ),
          ],
        ),
        if (i.notes.isNotEmpty) ...[
          pw.SizedBox(height: 12),
          pw.Text('Notes', style: t(11, bold: true)),
          pw.Text(latin(i.notes), style: t(10)),
        ],
        pw.SizedBox(height: 16),
        pw.Text('Summary by view', style: t(13, bold: true)),
        pw.SizedBox(height: 6),
        for (final ph in data.photos)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 2),
            child: pw.Row(
              children: [
                pw.SizedBox(
                  width: 120,
                  child: pw.Text(latin(ph.viewpointName), style: t(10)),
                ),
                pw.Text(
                  switch (ph.comparison) {
                    Comparison.compared =>
                      ph.confirmed == 0
                          ? 'No changes marked'
                          : '${ph.confirmed} change(s) marked',
                    Comparison.notAligned =>
                      'Not compared: photo did not match the baseline view',
                    Comparison.failed => 'Not compared: comparison failed',
                    Comparison.none => 'No baseline to compare with',
                  },
                  style: t(
                    10,
                    color: ph.confirmed > 0 ? PdfColors.red800 : grey,
                  ),
                ),
              ],
            ),
          ),
        pw.SizedBox(height: 18),
        pw.Container(
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: amber, width: 1.5),
          ),
          child: pw.Text(
            'How to read this report. Areas were suggested by comparing each '
            'photo with a baseline photo of the same view, and a person '
            'confirmed or dismissed every one. The comparison can miss real '
            'damage and can flag harmless differences. This report records '
            'what the photos show; it does not decide who is responsible.',
            style: t(9),
          ),
        ),
      ],
    ),
  );

  for (final ph in data.photos) {
    final current = await prepare(ph.path, 1100);
    final baselinePath = data.baselines[ph.id];
    final baseline = baselinePath == null
        ? null
        : await prepare(baselinePath, 700);
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(latin(ph.viewpointName), style: t(18, bold: true)),
            pw.Text(
              'Taken ${_date(ph.takenAt)}   SHA-256 ${ph.sha256.substring(0, 16)}...',
              style: t(8, color: grey),
            ),
            pw.SizedBox(height: 8),
            if (current == null)
              pw.Text('The photo could not be read.', style: t(10))
            else
              pw.Expanded(
                child: pw.Center(
                  child: pw.AspectRatio(
                    aspectRatio: _aspect(current),
                    child: pw.Stack(
                      children: [
                        pw.Positioned.fill(
                          child: pw.Image(
                            pw.MemoryImage(current),
                            fit: pw.BoxFit.fill,
                          ),
                        ),
                        pw.Positioned.fill(
                          child: pw.CustomPaint(
                            painter: (canvas, size) {
                              canvas
                                ..setStrokeColor(amber)
                                ..setLineWidth(2.5);
                              for (final f in ph.findings.where(
                                (f) => f.decision == Decision.confirmed,
                              )) {
                                // PDF's origin is bottom-left.
                                canvas.drawRect(
                                  f.x * size.x,
                                  size.y - (f.y + f.height) * size.y,
                                  f.width * size.x,
                                  f.height * size.y,
                                );
                                canvas.strokePath();
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            pw.SizedBox(height: 8),
            if (baseline != null)
              pw.Row(
                children: [
                  pw.SizedBox(
                    width: 90,
                    child: pw.Image(pw.MemoryImage(baseline)),
                  ),
                  pw.SizedBox(width: 8),
                  pw.Text(
                    'Baseline used for comparison\nSHA-256 ${ph.baselineSha256?.substring(0, 16) ?? '-'}...',
                    style: t(8, color: grey),
                  ),
                ],
              ),
            pw.SizedBox(height: 6),
            if (ph.findings
                .where((f) => f.decision == Decision.confirmed)
                .isEmpty)
              pw.Text('No changes marked.', style: t(10))
            else
              for (final (n, f)
                  in ph.findings
                      .where((f) => f.decision == Decision.confirmed)
                      .indexed)
                pw.Text(
                  '${n + 1}. ${f.source == FindingSource.manual ? 'Added by inspector' : 'Suggested, confirmed'}'
                  '${f.note.isEmpty ? '' : ': ${latin(f.note)}'}',
                  style: t(10),
                ),
          ],
        ),
      ),
    );
  }

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('Evidence', style: t(18, bold: true)),
          pw.SizedBox(height: 8),
          pw.Text(
            data.verified
                ? 'Checked when this report was made: the signature is valid '
                      'and every photo matches its recorded hash.'
                : 'WARNING: when this report was made the evidence did not '
                      'check out. Do not rely on it.',
            style: t(10, bold: !data.verified),
          ),
          pw.SizedBox(height: 10),
          pw.Text('Manifest SHA-256', style: t(9, color: grey)),
          pw.Text(i.manifestSha256 ?? '-', style: t(8)),
          pw.SizedBox(height: 6),
          pw.Text(
            'Signing key (Ed25519, public part)',
            style: t(9, color: grey),
          ),
          pw.Text(i.publicKey ?? '-', style: t(8)),
          pw.SizedBox(height: 6),
          pw.Text('Signature', style: t(9, color: grey)),
          pw.Text(i.signature ?? '-', style: t(8)),
          pw.SizedBox(height: 6),
          pw.Text('Key fingerprint', style: t(9, color: grey)),
          pw.Text(fingerprint, style: t(8)),
          pw.SizedBox(height: 14),
          pw.Text(
            'What this shows. The signature proves the inspection record and '
            'photos have not changed since this device signed them. It does '
            'not prove the date or place: times come from the phone\'s own '
            'clock, and the key is only as trustworthy as the device that '
            'holds it.',
            style: t(9),
          ),
          pw.SizedBox(height: 14),
          pw.Text('Photos', style: t(11, bold: true)),
          for (final ph in data.photos)
            pw.Text(
              '${latin(ph.viewpointName)}   ${p.basename(ph.path)}   ${ph.sha256}',
              style: t(7),
            ),
        ],
      ),
    ),
  );

  return doc.save();
}

double _aspect(Uint8List jpeg) {
  final d = img.decodeJpg(jpeg);
  return d == null || d.height == 0 ? 4 / 3 : d.width / d.height;
}
