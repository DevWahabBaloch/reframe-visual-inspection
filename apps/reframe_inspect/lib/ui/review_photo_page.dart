import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/services.dart';
import 'image_with_size.dart';
import 'theme.dart';

/// What the user chose when leaving the review.
enum ReviewResult { done, retake }

/// One inspection photo with its marked areas. While the inspection is open
/// each suggested area is confirmed or dismissed here and marks can be added;
/// afterwards it is read-only.
class ReviewPhotoPage extends StatefulWidget {
  const ReviewPhotoPage({
    super.key,
    required this.inspectionId,
    required this.photoId,
    this.readOnly = false,
  });

  final int inspectionId;
  final int photoId;
  final bool readOnly;

  @override
  State<ReviewPhotoPage> createState() => _ReviewPhotoPageState();
}

class _ReviewPhotoPageState extends State<ReviewPhotoPage> {
  InspectionPhoto? _photo;
  bool _tint = true;
  bool _adding = false;
  int? _selected;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_photo == null) _load();
  }

  Future<void> _load() async {
    final photos = await ServicesScope.of(
      context,
    ).store.photos(widget.inspectionId);
    final match = photos.where((p) => p.id == widget.photoId);
    if (mounted) setState(() => _photo = match.isEmpty ? null : match.single);
  }

  Future<void> _decide(Finding f, Decision d) async {
    await ServicesScope.of(context).store.decide(f, d);
    await _load();
  }

  Future<String?> _askNote(String initial) {
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Note'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'What is it? (optional)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _editNote(Finding f) async {
    final note = await _askNote(f.note);
    if (note == null || !mounted) return;
    await ServicesScope.of(context).store.decide(f, f.decision, note: note);
    await _load();
  }

  Future<void> _addMark(double x, double y) async {
    final photo = _photo!;
    final store = ServicesScope.of(context).store;
    final note = await _askNote('');
    if (note == null) return;
    await store.addManualFinding(photo, x: x - 0.06, y: y - 0.06, note: note);
    setState(() => _adding = false);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photo;
    if (photo == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final editable = !widget.readOnly;
    final canTint =
        photo.overlayPath != null && photo.comparison == Comparison.compared;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Palette.ink,
        title: Text(photo.viewpointName),
        actions: [
          if (canTint)
            IconButton(
              tooltip: _tint ? 'Hide tint' : 'Show tint',
              icon: Icon(_tint ? Icons.layers : Icons.layers_outlined),
              onPressed: () => setState(() => _tint = !_tint),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              flex: 5,
              child: ImageWithOverlay(
                path: photo.path,
                overlayPath: canTint && _tint ? photo.overlayPath : null,
                onTap: editable && _adding ? _addMark : null,
                overlay: IgnorePointer(
                  child: CustomPaint(
                    painter: _Boxes(photo.findings, _selected),
                  ),
                ),
              ),
            ),
            if (_adding)
              Container(
                width: double.infinity,
                color: Palette.signal,
                padding: const EdgeInsets.all(8),
                child: const Text(
                  'Tap the photo where the damage is',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Palette.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            _status(photo),
            Expanded(
              flex: 4,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                children: [
                  for (final (i, f) in photo.findings.indexed)
                    _FindingCard(
                      index: i + 1,
                      finding: f,
                      selected: _selected == f.id,
                      editable: editable,
                      onSelect: () => setState(
                        () => _selected = _selected == f.id ? null : f.id,
                      ),
                      onConfirm: () => _decide(f, Decision.confirmed),
                      onDismiss: () => _decide(f, Decision.dismissed),
                      onNote: () => _editNote(f),
                      onDelete: () async {
                        await ServicesScope.of(
                          context,
                        ).store.deleteManualFinding(f);
                        await _load();
                      },
                    ),
                  if (photo.findings.isEmpty &&
                      photo.comparison == Comparison.compared)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                        'No differences found. You can still mark anything you see.',
                        style: TextStyle(color: Palette.muted),
                      ),
                    ),
                ],
              ),
            ),
            if (editable)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () =>
                            Navigator.pop(context, ReviewResult.retake),
                        child: const Text('Retake'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => setState(() => _adding = !_adding),
                        icon: const Icon(Icons.add_location_alt_outlined),
                        label: Text(_adding ? 'Cancel' : 'Add mark'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: () =>
                            Navigator.pop(context, ReviewResult.done),
                        child: Text(photo.pending > 0 ? 'Later' : 'Done'),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _status(InspectionPhoto photo) {
    final (String text, Color color) = switch (photo.comparison) {
      Comparison.compared => (
        photo.pending > 0
            ? '${photo.pending} suggested ${photo.pending == 1 ? 'area needs' : 'areas need'} your decision'
            : '${photo.confirmed} confirmed',
        photo.pending > 0 ? Palette.signal : Palette.muted,
      ),
      Comparison.notAligned => (
        'This photo does not match the baseline view, so it was not compared. '
            'Retake it from the baseline position, or mark anything you see yourself.',
        Palette.signal,
      ),
      Comparison.failed => (
        'The comparison failed. You can mark anything you see yourself.',
        Palette.alert,
      ),
      Comparison.none => (
        'There is no baseline for this view, so nothing was compared.',
        Palette.muted,
      ),
    };
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Palette.panel,
        border: Border(left: BorderSide(color: color, width: 4)),
      ),
      child: Text(text, style: const TextStyle(fontSize: 14)),
    );
  }
}

class _Boxes extends CustomPainter {
  _Boxes(this.findings, this.selected);

  final List<Finding> findings;
  final int? selected;

  @override
  void paint(Canvas canvas, Size size) {
    for (final f in findings) {
      if (f.decision == Decision.dismissed && f.id != selected) continue;
      final color = switch (f.decision) {
        Decision.pending => Palette.signal,
        Decision.confirmed => Palette.alert,
        Decision.dismissed => Palette.muted,
      };
      canvas.drawRect(
        Rect.fromLTWH(
          f.x * size.width,
          f.y * size.height,
          f.width * size.width,
          f.height * size.height,
        ),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = f.id == selected ? 4 : 2.5,
      );
    }
  }

  @override
  bool shouldRepaint(_Boxes old) =>
      old.findings != findings || old.selected != selected;
}

class _FindingCard extends StatelessWidget {
  const _FindingCard({
    required this.index,
    required this.finding,
    required this.selected,
    required this.editable,
    required this.onSelect,
    required this.onConfirm,
    required this.onDismiss,
    required this.onNote,
    required this.onDelete,
  });

  final int index;
  final Finding finding;
  final bool selected;
  final bool editable;
  final VoidCallback onSelect, onConfirm, onDismiss, onNote, onDelete;

  @override
  Widget build(BuildContext context) {
    final f = finding;
    final manual = f.source == FindingSource.manual;
    final color = switch (f.decision) {
      Decision.pending => Palette.signal,
      Decision.confirmed => Palette.alert,
      Decision.dismissed => Palette.muted,
    };
    return Card(
      color: Palette.panel,
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: BorderSide(color: selected ? color : Palette.line),
      ),
      child: InkWell(
        onTap: onSelect,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.crop_square, size: 16, color: color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${manual ? 'Your mark' : 'Suggested area'} $index  ·  ${switch (f.decision) {
                        Decision.pending => 'needs a decision',
                        Decision.confirmed => 'confirmed',
                        Decision.dismissed => 'dismissed',
                      }}',
                      style: const TextStyle(fontSize: 14),
                    ),
                  ),
                ],
              ),
              if (f.note.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    f.note,
                    style: const TextStyle(color: Palette.muted),
                  ),
                ),
              if (editable)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      if (!manual && f.decision != Decision.confirmed)
                        FilledButton.tonal(
                          onPressed: onConfirm,
                          child: const Text('Confirm'),
                        ),
                      if (!manual && f.decision != Decision.dismissed)
                        OutlinedButton(
                          onPressed: onDismiss,
                          child: const Text('Dismiss'),
                        ),
                      TextButton(onPressed: onNote, child: const Text('Note')),
                      if (manual)
                        TextButton(
                          onPressed: onDelete,
                          child: const Text('Delete'),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
