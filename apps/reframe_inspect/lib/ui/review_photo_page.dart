import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/services.dart';
import 'compare.dart';
import 'image_with_size.dart';
import 'motion.dart';
import 'theme.dart';
import 'widgets.dart';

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
    this.allowRetake = true,
    this.previewPath,
  });

  final int inspectionId;
  final int photoId;
  final bool readOnly;

  /// False where the caller cannot act on [ReviewResult.retake].
  final bool allowRetake;

  /// The photo, already known to the caller, so it can fly in while loading.
  final String? previewPath;

  @override
  State<ReviewPhotoPage> createState() => _ReviewPhotoPageState();
}

class _ReviewPhotoPageState extends State<ReviewPhotoPage> {
  InspectionPhoto? _photo;
  bool _tint = true;
  bool _adding = false;
  int? _selected;
  bool _comparing = false;

  /// The baseline this photo was compared with, if it is still the current one.
  String? _baseline;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_photo == null) _load();
  }

  Future<void> _load() async {
    final store = ServicesScope.of(context).store;
    final photos = await store.photos(widget.inspectionId);
    final match = photos.where((p) => p.id == widget.photoId);
    if (mounted) setState(() => _photo = match.isEmpty ? null : match.single);
    if (match.isEmpty || _baseline != null) return;
    final photo = match.single;
    final inspection = await store.inspection(widget.inspectionId);
    if (inspection == null || photo.baselineSha256 == null) return;
    final views = await store.viewpoints(inspection.assetId);
    for (final v in views) {
      // A retaken baseline has another hash, and would compare the wrong photo.
      if (v.id == photo.viewpointId &&
          v.sha256 == photo.baselineSha256 &&
          v.photoPath != null &&
          mounted) {
        setState(() => _baseline = v.photoPath);
      }
    }
  }

  Future<void> _decide(Finding f, Decision d) async {
    d == Decision.confirmed ? Haptics.medium() : Haptics.light();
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

  Widget _shuttle(String path) => Image.file(File(path), fit: BoxFit.contain);

  @override
  Widget build(BuildContext context) {
    final photo = _photo;
    final tag = 'photo-${widget.photoId}';
    final preview = widget.previewPath;
    if (photo == null) {
      return Scaffold(
        appBar: AppBar(),
        body: preview == null
            ? const Skeleton(rows: 2, height: 200)
            : Center(
                child: Hero(tag: tag, child: _shuttle(preview)),
              ),
      );
    }
    final c = context.colors;
    final editable = !widget.readOnly;
    final canTint =
        photo.overlayPath != null && photo.comparison == Comparison.compared;
    final comparing = _comparing && _baseline != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(photo.viewpointName),
        actions: [
          if (canTint && !comparing)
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
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.screen),
                child: Hero(
                  tag: tag,
                  flightShuttleBuilder: (_, _, _, _, _) => _shuttle(photo.path),
                  child: ImageWithOverlay(
                    path: photo.path,
                    overlayPath: canTint && _tint && !comparing
                        ? photo.overlayPath
                        : null,
                    onTap: editable && _adding ? _addMark : null,
                    overlay: comparing
                        ? CompareSlider(baselinePath: _baseline!)
                        : IgnorePointer(
                            child: _MarkLayer(photo.findings, _selected),
                          ),
                  ),
                ),
              ),
            ),
            if (_baseline != null)
              Padding(
                padding: const EdgeInsets.only(top: Gap.m),
                child: SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: false, label: Text('Marks')),
                    ButtonSegment(value: true, label: Text('Compare')),
                  ],
                  selected: {comparing},
                  onSelectionChanged: (v) {
                    Haptics.select();
                    setState(() {
                      _comparing = v.single;
                      _adding = false;
                    });
                  },
                ),
              ),
            Expanded(
              flex: 5,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  Gap.screen,
                  Gap.s,
                  Gap.screen,
                  Gap.s,
                ),
                children: [
                  // Scrolls with the findings, which need the room on small
                  // screens more than this does.
                  Padding(
                    padding: const EdgeInsets.only(top: Gap.xs, bottom: Gap.s),
                    child: _adding
                        ? Notice(
                            color: c.attention,
                            icon: Icons.touch_app_outlined,
                            body: 'Tap the photo where the damage is',
                          )
                        : _status(photo),
                  ),
                  for (final (i, f) in photo.findings.indexed)
                    Reveal(
                      key: ValueKey(f.id),
                      index: i,
                      child: _FindingCard(
                        index: i + 1,
                        finding: f,
                        selected: _selected == f.id,
                        editable: editable,
                        onSelect: () => setState(() {
                          _selected = _selected == f.id ? null : f.id;
                          _comparing = false;
                        }),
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
                    ),
                  if (photo.findings.isEmpty &&
                      photo.comparison == Comparison.compared)
                    Padding(
                      padding: const EdgeInsets.all(Gap.m),
                      child: Text(
                        'No differences found. You can still mark anything you see.',
                        textAlign: TextAlign.center,
                        style: context.type.bodyMedium?.copyWith(
                          color: c.muted,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (editable) _actions(photo),
          ],
        ),
      ),
    );
  }

  Widget _actions(InspectionPhoto photo) {
    const tight = ButtonStyle(
      padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: Gap.s)),
    );
    return BottomActions(
      children: [
        Row(
          children: [
            if (widget.allowRetake) ...[
              Expanded(
                child: OutlinedButton(
                  style: tight,
                  onPressed: () => Navigator.pop(context, ReviewResult.retake),
                  child: const Text('Retake'),
                ),
              ),
              const SizedBox(width: Gap.s),
            ],
            Expanded(
              child: OutlinedButton(
                style: tight,
                onPressed: () => setState(() {
                  _adding = !_adding;
                  _comparing = false;
                }),
                child: Text(_adding ? 'Cancel' : 'Add mark'),
              ),
            ),
            const SizedBox(width: Gap.s),
            Expanded(
              child: PressScale(
                child: FilledButton(
                  style: tight,
                  onPressed: () => Navigator.pop(context, ReviewResult.done),
                  child: Text(photo.pending > 0 ? 'Later' : 'Done'),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _status(InspectionPhoto photo) {
    final c = context.colors;
    final (
      String text,
      Color color,
      IconData icon,
    ) = switch (photo.comparison) {
      Comparison.compared =>
        photo.pending > 0
            ? (
                '${photo.pending} suggested ${photo.pending == 1 ? 'area needs' : 'areas need'} your decision',
                c.attention,
                Icons.help_outline,
              )
            : (
                '${photo.confirmed} confirmed',
                photo.confirmed > 0 ? c.alert : c.good,
                photo.confirmed > 0
                    ? Icons.flag_outlined
                    : Icons.check_circle_outline,
              ),
      Comparison.notAligned => (
        'This photo does not match the baseline view, so it was not compared. '
            'Retake it from the baseline position, or mark anything you see yourself.',
        c.attention,
        Icons.crop_free,
      ),
      Comparison.failed => (
        'The comparison failed. You can mark anything you see yourself.',
        c.alert,
        Icons.error_outline,
      ),
      Comparison.none => (
        'There is no baseline for this view, so nothing was compared.',
        c.muted,
        Icons.info_outline,
      ),
    };
    return Notice(color: color, icon: icon, body: text);
  }
}

/// The marked areas, which draw in when the photo opens.
class _MarkLayer extends StatelessWidget {
  const _MarkLayer(this.findings, this.selected);

  final List<Finding> findings;
  final int? selected;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: reduceMotion(context) ? 1 : 0, end: 1),
    duration: const Duration(milliseconds: 500),
    curve: Motion.snap,
    builder: (context, t, _) =>
        CustomPaint(painter: _Boxes(findings, selected, t)),
  );
}

class _Boxes extends CustomPainter {
  _Boxes(this.findings, this.selected, this.settle);

  final List<Finding> findings;
  final int? selected;

  /// 0 as the marks appear, 1 once they sit on their areas.
  final double settle;

  @override
  void paint(Canvas canvas, Size size) {
    // Marks sit on photographs, so they keep the bright set in both themes.
    const c = ReframeColors.dark;
    for (final f in findings) {
      if (f.decision == Decision.dismissed && f.id != selected) continue;
      final color = switch (f.decision) {
        Decision.pending => c.attention,
        Decision.confirmed => c.alert,
        Decision.dismissed => c.muted,
      };
      final area = Rect.fromLTWH(
        f.x * size.width,
        f.y * size.height,
        f.width * size.width,
        f.height * size.height,
      ).inflate(4);
      // A thin scratch still gets four separate corners.
      final box = Rect.fromCenter(
        center: area.center,
        width: math.max(area.width, 36),
        height: math.max(area.height, 36),
      ).inflate(18 * (1 - settle));
      final stroke = f.id == selected ? 4.0 : 3.0;
      final arm = (box.shortestSide * 0.3).clamp(10.0, 18.0);
      canvas
        ..save()
        ..translate(box.left, box.top);
      // A dark edge keeps the marks visible on pale paint.
      BracketPainter(
        color: Colors.black54,
        stroke: stroke + 2.5,
        // Keeps both strokes on the same centre line.
        inset: -1.25,
        arm: arm,
      ).paint(canvas, box.size);
      BracketPainter(
        color: color,
        stroke: stroke,
        arm: arm,
      ).paint(canvas, box.size);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Boxes old) =>
      old.findings != findings ||
      old.selected != selected ||
      old.settle != settle;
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
    final c = context.colors;
    final (Color color, String state, IconData icon) = switch (f.decision) {
      Decision.pending => (c.attention, 'Needs a decision', Icons.help_outline),
      Decision.confirmed => (c.alert, 'Confirmed', Icons.flag_outlined),
      Decision.dismissed => (c.muted, 'Dismissed', Icons.block),
    };
    return Tile(
      onTap: onSelect,
      borderColor: selected ? color : null,
      padding: const EdgeInsets.fromLTRB(Gap.l, Gap.m, Gap.l, Gap.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${manual ? 'Your mark' : 'Suggested area'} $index',
                  style: context.type.titleSmall,
                ),
              ),
              Status(state, color: color, icon: icon),
            ],
          ),
          if (f.note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Gap.xs),
              child: Text(f.note, style: context.type.bodySmall),
            ),
          if (editable)
            Padding(
              padding: const EdgeInsets.only(top: Gap.m),
              child: Wrap(
                spacing: Gap.s,
                runSpacing: Gap.s,
                children: [
                  if (!manual && f.decision != Decision.confirmed)
                    FilledButton(
                      style: _compact,
                      onPressed: onConfirm,
                      child: const Text('Confirm'),
                    ),
                  if (!manual && f.decision != Decision.dismissed)
                    OutlinedButton(
                      style: _compact,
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
    );
  }

  static const _compact = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(88, 48)),
  );
}
