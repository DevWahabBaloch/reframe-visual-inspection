import 'dart:io';

import 'package:flutter/material.dart';
import 'package:reframe_camera/reframe_camera.dart';

import '../data/models.dart';
import '../data/report_service.dart';
import '../data/services.dart';
import 'capture_screen.dart';
import 'inspection_detail_page.dart';
import 'motion.dart';
import 'review_photo_page.dart';
import 'scanning.dart';
import 'theme.dart';
import 'widgets.dart';

/// An inspection in progress: photograph each view lined up with its
/// baseline, review what the comparison marks, then sign and finish.
class InspectionPage extends StatefulWidget {
  const InspectionPage({super.key, required this.inspectionId});

  final int inspectionId;

  @override
  State<InspectionPage> createState() => _InspectionPageState();
}

class _InspectionPageState extends State<InspectionPage> {
  Inspection? _inspection;
  Asset? _asset;
  List<Viewpoint> _views = const [];
  List<InspectionPhoto> _photos = const [];
  bool _loaded = false;
  bool _busy = false;

  /// The photo being compared, shown while that runs.
  String? _comparing;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _load();
    }
  }

  Future<void> _load() async {
    final store = ServicesScope.of(context).store;
    final inspection = await store.inspection(widget.inspectionId);
    if (inspection == null) return;
    final asset = await store.asset(inspection.assetId);
    final views = await store.viewpoints(inspection.assetId);
    final photos = await store.photos(inspection.id);
    if (mounted) {
      setState(() {
        _inspection = inspection;
        _asset = asset;
        _views = views;
        _photos = photos;
      });
    }
  }

  InspectionPhoto? _photoFor(Viewpoint v) {
    for (final p in _photos) {
      if (p.viewpointId == v.id) return p;
    }
    return null;
  }

  /// Photographs [view], compares it, and lets the user review the result.
  Future<void> _photograph(Viewpoint view) async {
    final services = ServicesScope.of(context);
    final navigator = Navigator.of(context);
    final inspection = _inspection!;
    while (mounted) {
      final captured = await navigator.push<CaptureResult>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => CaptureScreen(
            title: view.hasBaseline
                ? '${view.name}: line up with the baseline'
                : '${view.name} (no baseline to line up with)',
            referencePath: view.photoPath,
          ),
        ),
      );
      if (captured == null || !mounted) return;

      setState(() {
        _busy = true;
        _comparing = view.hasBaseline ? captured.path : null;
      });
      ChangeReading? change;
      if (view.hasBaseline) {
        final stamp = DateTime.now().millisecondsSinceEpoch;
        final temp =
            '${services.store.inspectionDirectory(inspection.assetId, inspection.id).path}'
            '/tmp_$stamp.png';
        try {
          change = await services.vision.compareChange(
            referencePath: view.photoPath!,
            currentPath: captured.path,
            overlayPath: temp,
          );
        } catch (e) {
          debugPrint('$e');
        }
      }
      InspectionPhoto? added;
      try {
        added = await services.store.addPhoto(
          inspection: inspection,
          view: view,
          sourcePath: captured.path,
          takenAt: DateTime.fromMillisecondsSinceEpoch(
            captured.capturedAtEpochMs,
          ),
          change: change,
          compared: view.hasBaseline,
        );
      } catch (e) {
        debugPrint('$e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('The photo could not be saved.')),
          );
        }
      }
      try {
        File(captured.path).deleteSync();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _busy = false;
        _comparing = null;
      });
      await _load();
      if (added == null) return;

      final result = await navigator.push<ReviewResult>(
        MaterialPageRoute(
          builder: (_) =>
              ReviewPhotoPage(inspectionId: inspection.id, photoId: added!.id),
        ),
      );
      await _load();
      if (result != ReviewResult.retake) return;
    }
  }

  Future<void> _review(InspectionPhoto photo) async {
    final view = _views.where((v) => v.id == photo.viewpointId);
    final result = await Navigator.of(context).push<ReviewResult>(
      MaterialPageRoute(
        builder: (_) => ReviewPhotoPage(
          inspectionId: photo.inspectionId,
          photoId: photo.id,
          previewPath: photo.path,
        ),
      ),
    );
    await _load();
    if (result == ReviewResult.retake && view.isNotEmpty && mounted) {
      await _photograph(view.single);
    }
  }

  Future<void> _finish() async {
    final done = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => FinishPage(
          inspectionId: widget.inspectionId,
          totalViews: _views.length,
        ),
      ),
    );
    if (done != null && mounted) {
      await Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute(
          builder: (_) =>
              InspectionDetailPage(inspectionId: done, celebrate: true),
        ),
      );
    } else {
      await _load();
    }
  }

  Future<void> _discard() async {
    final services = ServicesScope.of(context);
    final navigator = Navigator.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard this inspection?'),
        content: const Text(
          'Its photos and marks are deleted. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: context.colors.alert),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await services.store.deleteInspection(_inspection!);
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final inspection = _inspection;
    if (inspection == null) {
      return Scaffold(appBar: AppBar(), body: const Skeleton(rows: 4));
    }
    final next = _views.where((v) => _photoFor(v) == null).firstOrNull;
    final pending = _photos.fold<int>(0, (n, p) => n + p.pending);
    final c = context.colors;
    final page = Scaffold(
      appBar: AppBar(
        actions: [
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (_) => _discard(),
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'discard',
                child: Text('Discard inspection'),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  Gap.screen,
                  Gap.xs,
                  Gap.screen,
                  Gap.s,
                ),
                children: [
                  PageTitle(inspection.label, subtitle: _asset?.name ?? ''),
                  const SizedBox(height: Gap.l),
                  ExcludeSemantics(
                    child: Row(
                      children: [
                        for (final v in _views)
                          Expanded(
                            child: AnimatedContainer(
                              duration: Motion.enter,
                              height: 6,
                              margin: const EdgeInsets.only(right: 3),
                              decoration: BoxDecoration(
                                color: _photoFor(v) == null
                                    ? c.line
                                    : _state(v).$2,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Gap.s),
                  Text(
                    '${_photos.length} of ${_views.length} views photographed'
                    '${pending > 0 ? '  ·  $pending to review' : ''}',
                    style: context.type.bodySmall?.copyWith(
                      fontFeatures: digits,
                    ),
                  ),
                  const SizedBox(height: Gap.l),
                  for (final (i, v) in _views.indexed)
                    Reveal(key: ValueKey(v.id), index: i, child: _row(v)),
                ],
              ),
            ),
            BottomActions(
              children: [
                PressScale(
                  enabled: !_busy,
                  child: FilledButton.icon(
                    onPressed: _busy
                        ? null
                        : next != null
                        ? () => _photograph(next)
                        : _finish,
                    icon: Icon(
                      next != null ? Icons.photo_camera_outlined : Icons.check,
                    ),
                    label: Text(
                      _busy
                          ? 'Comparing...'
                          : next != null
                          ? 'Photograph ${next.name}'
                          : 'Review and finish',
                    ),
                  ),
                ),
                if (next != null && _photos.isNotEmpty)
                  TextButton(
                    onPressed: _busy ? null : _finish,
                    child: const Text('Finish without the remaining views'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    return Stack(
      children: [
        page,
        Positioned.fill(
          child: AnimatedSwitcher(
            duration: Motion.state,
            child: _comparing == null ? null : Scanning(path: _comparing!),
          ),
        ),
      ],
    );
  }

  (String, Color, IconData) _state(Viewpoint view) {
    final c = context.colors;
    final photo = _photoFor(view);
    if (photo == null) {
      return ('Not photographed', c.muted, Icons.radio_button_unchecked);
    }
    return switch (photo.comparison) {
      Comparison.compared =>
        photo.pending > 0
            ? ('${photo.pending} to review', c.attention, Icons.help_outline)
            : photo.confirmed > 0
            ? ('${photo.confirmed} marked', c.alert, Icons.flag_outlined)
            : ('No changes', c.good, Icons.check_circle_outline),
      Comparison.notAligned => (
        'Did not match baseline',
        c.attention,
        Icons.crop_free,
      ),
      Comparison.failed => ('Not compared', c.attention, Icons.error_outline),
      Comparison.none => ('No baseline', c.muted, Icons.remove_circle_outline),
    };
  }

  Widget _row(Viewpoint view) {
    final photo = _photoFor(view);
    final (status, color, icon) = _state(view);
    return Tile(
      onTap: _busy
          ? null
          : () => photo == null ? _photograph(view) : _review(photo),
      child: Row(
        children: [
          PhotoThumb(
            path: photo?.path ?? view.photoPath,
            size: 64,
            dim: photo == null,
            mark: photo == null ? context.colors.line : color,
            heroTag: photo == null ? null : 'photo-${photo.id}',
          ),
          const SizedBox(width: Gap.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(view.name, style: context.type.titleMedium),
                const SizedBox(height: Gap.xs),
                Status(status, color: color, icon: icon),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: context.colors.muted),
        ],
      ),
    );
  }
}

/// Notes, a last check, then signing. Pops with the inspection id when done.
class FinishPage extends StatefulWidget {
  const FinishPage({
    super.key,
    required this.inspectionId,
    required this.totalViews,
  });

  final int inspectionId;
  final int totalViews;

  @override
  State<FinishPage> createState() => _FinishPageState();
}

class _FinishPageState extends State<FinishPage> {
  final _notes = TextEditingController();
  List<InspectionPhoto> _photos = const [];
  bool _working = false;
  String? _error;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final store = ServicesScope.of(context).store;
    store.photos(widget.inspectionId).then((p) {
      if (mounted) setState(() => _photos = p);
    });
    store.inspection(widget.inspectionId).then((i) {
      if (mounted && i != null) _notes.text = i.notes;
    });
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  /// Settles one outstanding photo without leaving the finishing step.
  Future<void> _resolve(InspectionPhoto photo) async {
    final store = ServicesScope.of(context).store;
    await Navigator.of(context).push<ReviewResult>(
      MaterialPageRoute(
        builder: (_) => ReviewPhotoPage(
          inspectionId: widget.inspectionId,
          photoId: photo.id,
          allowRetake: false,
          previewPath: photo.path,
        ),
      ),
    );
    final photos = await store.photos(widget.inspectionId);
    if (mounted) setState(() => _photos = photos);
  }

  Future<void> _sign() async {
    Haptics.medium();
    final services = ServicesScope.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      await services.store.setInspectionNotes(widget.inspectionId, _notes.text);
      await services.store.complete(widget.inspectionId, services.signer);
      await makeReport(services, widget.inspectionId);
      navigator.pop(widget.inspectionId);
    } on StateError catch (e) {
      setState(() {
        _working = false;
        _error = e.message;
      });
    } catch (e) {
      debugPrint('$e');
      setState(() {
        _working = false;
        _error =
            'The inspection could not be finished. Check there is free storage and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = _photos.fold<int>(0, (n, p) => n + p.pending);
    final confirmed = _photos.fold<int>(0, (n, p) => n + p.confirmed);
    final skipped = widget.totalViews - _photos.length;
    final c = context.colors;
    final open = _photos.where((p) => p.pending > 0).firstOrNull;
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  Gap.screen,
                  Gap.xs,
                  Gap.screen,
                  Gap.screen,
                ),
                children: [
                  const PageTitle('Finish inspection'),
                  const SizedBox(height: Gap.l),
                  Tile(
                    padding: const EdgeInsets.all(Gap.l),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_photos.length} photos  ·  $confirmed ${confirmed == 1 ? 'change' : 'changes'} marked',
                          style: context.type.titleMedium?.copyWith(
                            fontFeatures: digits,
                          ),
                        ),
                        const SizedBox(height: Gap.m),
                        Wrap(
                          spacing: Gap.s,
                          runSpacing: Gap.s,
                          children: [
                            for (final p in _photos)
                              PhotoThumb(
                                path: p.path,
                                size: 56,
                                mark: p.pending > 0
                                    ? c.attentionFill
                                    : p.confirmed > 0
                                    ? c.alert
                                    : c.good,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (skipped > 0)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Gap.s),
                      child: Notice(
                        color: c.attention,
                        icon: Icons.no_photography_outlined,
                        body:
                            '$skipped ${skipped == 1 ? 'view was' : 'views were'} not photographed and will be listed as missing.',
                      ),
                    ),
                  if (open != null)
                    Notice(
                      color: c.attention,
                      icon: Icons.help_outline,
                      body:
                          '$pending suggested ${pending == 1 ? 'area still needs' : 'areas still need'} '
                          'a decision. Confirm or dismiss each one.',
                      action: Padding(
                        padding: const EdgeInsets.only(top: Gap.s),
                        child: OutlinedButton(
                          onPressed: () => _resolve(open),
                          child: Text('Review ${open.viewpointName}'),
                        ),
                      ),
                    ),
                  const SectionTitle('Notes (optional)'),
                  TextField(
                    controller: _notes,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      hintText:
                          'Fuel level, mileage, anything the photos do not show',
                    ),
                  ),
                  const SizedBox(height: Gap.l),
                  Text(
                    'Finishing signs the inspection and makes the report. After that '
                    'it cannot be changed.',
                    style: context.type.bodySmall,
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: Gap.m),
                      child: Notice(
                        color: c.alert,
                        icon: Icons.error_outline,
                        body: _error,
                      ),
                    ),
                ],
              ),
            ),
            BottomActions(
              children: [
                PressScale(
                  enabled: !_working && pending == 0 && _photos.isNotEmpty,
                  child: FilledButton.icon(
                    onPressed: _working || pending > 0 || _photos.isEmpty
                        ? null
                        : _sign,
                    icon: _working
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.draw_outlined),
                    label: Text(
                      _working
                          ? 'Signing and making the report...'
                          : 'Sign and finish',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
