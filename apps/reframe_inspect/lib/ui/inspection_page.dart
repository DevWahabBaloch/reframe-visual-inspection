import 'dart:io';

import 'package:flutter/material.dart';
import 'package:reframe_camera/reframe_camera.dart';

import '../data/models.dart';
import '../data/report_service.dart';
import '../data/services.dart';
import 'capture_screen.dart';
import 'inspection_detail_page.dart';
import 'review_photo_page.dart';
import 'theme.dart';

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

      setState(() => _busy = true);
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
      setState(() => _busy = false);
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
          builder: (_) => InspectionDetailPage(inspectionId: done),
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
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final next = _views.where((v) => _photoFor(v) == null).firstOrNull;
    final pending = _photos.fold<int>(0, (n, p) => n + p.pending);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Palette.ink,
        title: Text('${_asset?.name ?? ''}  ·  ${inspection.label}'),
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
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                children: [
                  Text(
                    '${_photos.length} of ${_views.length} views photographed'
                    '${pending > 0 ? '  ·  $pending to review' : ''}',
                    style: const TextStyle(color: Palette.muted),
                  ),
                  const SizedBox(height: 8),
                  for (final v in _views) _row(v),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton.icon(
                      onPressed: _busy
                          ? null
                          : next != null
                          ? () => _photograph(next)
                          : _finish,
                      icon: _busy
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              next != null
                                  ? Icons.photo_camera_outlined
                                  : Icons.check,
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
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(Viewpoint view) {
    final photo = _photoFor(view);
    final (String status, Color color) = photo == null
        ? ('Not photographed', Palette.muted)
        : switch (photo.comparison) {
            Comparison.compared =>
              photo.pending > 0
                  ? ('${photo.pending} to review', Palette.signal)
                  : photo.confirmed > 0
                  ? ('${photo.confirmed} marked', Palette.alert)
                  : ('No changes', Palette.good),
            Comparison.notAligned => ('Did not match baseline', Palette.signal),
            Comparison.failed => ('Not compared', Palette.signal),
            Comparison.none => ('No baseline', Palette.muted),
          };
    return InkWell(
      onTap: _busy
          ? null
          : () => photo == null ? _photograph(view) : _review(photo),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox.square(
                dimension: 56,
                child: photo != null
                    ? Image.file(
                        File(photo.path),
                        fit: BoxFit.cover,
                        cacheWidth: 160,
                      )
                    : view.hasBaseline
                    ? Opacity(
                        opacity: 0.45,
                        child: Image.file(
                          File(view.photoPath!),
                          fit: BoxFit.cover,
                          cacheWidth: 160,
                        ),
                      )
                    : const ColoredBox(color: Palette.panel),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(view.name, style: const TextStyle(fontSize: 16)),
            ),
            Text(status, style: TextStyle(color: color, fontSize: 13)),
            const Icon(Icons.chevron_right, color: Palette.muted),
          ],
        ),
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

  Future<void> _sign() async {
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
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Palette.ink,
        title: const Text('Finish inspection'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    '${_photos.length} photos  ·  $confirmed changes marked',
                  ),
                  if (skipped > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        '$skipped ${skipped == 1 ? 'view was' : 'views were'} not photographed and will be listed as missing.',
                        style: const TextStyle(color: Palette.signal),
                      ),
                    ),
                  if (pending > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        '$pending suggested ${pending == 1 ? 'area still needs' : 'areas still need'} '
                        'a decision. Go back and confirm or dismiss each one.',
                        style: const TextStyle(color: Palette.alert),
                      ),
                    ),
                  const SizedBox(height: 20),
                  const Text('NOTES (OPTIONAL)', style: labelStyle),
                  TextField(
                    controller: _notes,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      hintText:
                          'Fuel level, mileage, anything the photos do not show',
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Finishing signs the inspection and makes the report. After that '
                    'it cannot be changed.',
                    style: TextStyle(color: Palette.muted),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: Palette.alert),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: _working || pending > 0 || _photos.isEmpty
                      ? null
                      : _sign,
                  child: Text(
                    _working
                        ? 'Signing and making the report...'
                        : 'Sign and finish',
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
