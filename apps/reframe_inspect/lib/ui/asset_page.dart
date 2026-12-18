import 'dart:io';

import 'package:flutter/material.dart';
import 'package:reframe_camera/reframe_camera.dart';

import '../data/models.dart';
import '../data/services.dart';
import 'capture_screen.dart';
import 'format.dart';
import 'inspection_detail_page.dart';
import 'inspection_page.dart';
import 'theme.dart';

class AssetPage extends StatefulWidget {
  const AssetPage({super.key, required this.assetId});

  final int assetId;

  @override
  State<AssetPage> createState() => _AssetPageState();
}

class _AssetPageState extends State<AssetPage> {
  Asset? _asset;
  List<Viewpoint> _views = const [];
  List<Inspection> _inspections = const [];
  bool _loaded = false;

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
    final asset = await store.asset(widget.assetId);
    final views = await store.viewpoints(widget.assetId);
    final inspections = await store.inspections(widget.assetId);
    if (mounted) {
      setState(() {
        _asset = asset;
        _views = views;
        _inspections = inspections;
      });
    }
  }

  Future<CaptureResult?> _capture(Viewpoint view) =>
      Navigator.of(context).push<CaptureResult>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => CaptureScreen(
            title: 'Baseline: ${view.name}',
            hint:
                'Stand where you will stand next time and frame the whole '
                '${view.name.toLowerCase()} view. Include fixed things like '
                'the ground and surroundings so later photos can line up.',
          ),
        ),
      );

  Future<void> _takeBaseline(Viewpoint view) async {
    final store = ServicesScope.of(context).store;
    final photo = await _capture(view);
    if (photo == null || !mounted) return;
    await store.setBaseline(
      view,
      photo.path,
      takenAt: DateTime.fromMillisecondsSinceEpoch(photo.capturedAtEpochMs),
    );
    try {
      File(photo.path).deleteSync();
    } catch (_) {}
    await _load();
  }

  Future<void> _takeMissing() async {
    for (final view in _views.where((v) => !v.hasBaseline).toList()) {
      if (!mounted) return;
      final store = ServicesScope.of(context).store;
      final photo = await _capture(view);
      if (photo == null) break; // the user backed out
      await store.setBaseline(view, photo.path);
      try {
        File(photo.path).deleteSync();
      } catch (_) {}
      await _load();
    }
  }

  Future<void> _viewTapped(Viewpoint view) async {
    if (!view.hasBaseline) return _takeBaseline(view);
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Retake baseline'),
              subtitle: const Text(
                'Later inspections compare with the new photo',
              ),
              onTap: () => Navigator.pop(context, 'retake'),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Rename view'),
              onTap: () => Navigator.pop(context, 'rename'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Palette.alert),
              title: const Text('Remove view'),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    final store = ServicesScope.of(context).store;
    switch (action) {
      case 'retake':
        await _takeBaseline(view);
      case 'rename':
        final name = await _ask('Rename view', view.name);
        if (name != null) await store.renameViewpoint(view.id, name);
        await _load();
      case 'delete':
        await store.deleteViewpoint(view);
        await _load();
    }
  }

  Future<String?> _ask(String title, String initial) {
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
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

  Future<void> _addView() async {
    final name = await _ask('New view', '');
    if (name == null || name.trim().isEmpty || !mounted) return;
    await ServicesScope.of(context).store.addViewpoint(widget.assetId, name);
    await _load();
  }

  Future<void> _newInspection() async {
    final services = ServicesScope.of(context);
    final navigator = Navigator.of(context);
    final labels = ['Check-out', 'Check-in', 'Routine check', 'Incident'];
    final inspector = await services.store.setting('inspector') ?? '';
    if (!mounted) return;
    final label = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'What kind of inspection?',
                style: TextStyle(fontSize: 18),
              ),
            ),
            for (final l in labels)
              ListTile(title: Text(l), onTap: () => Navigator.pop(context, l)),
          ],
        ),
      ),
    );
    if (label == null) return;
    final inspection = await services.store.startInspection(
      assetId: widget.assetId,
      label: label,
      inspector: inspector,
    );
    await navigator.push<void>(
      MaterialPageRoute(
        builder: (_) => InspectionPage(inspectionId: inspection.id),
      ),
    );
    await _load();
  }

  Future<void> _openInspection(Inspection i) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => i.isComplete
            ? InspectionDetailPage(inspectionId: i.id)
            : InspectionPage(inspectionId: i.id),
      ),
    );
    await _load();
  }

  Future<void> _deleteAsset() async {
    final store = ServicesScope.of(context).store;
    final navigator = Navigator.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${_asset!.name}?'),
        content: Text(
          'Its baseline photos and all ${_inspections.length} inspections and '
          'reports are removed from this phone. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await store.deleteAsset(widget.assetId);
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final asset = _asset;
    if (asset == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final missing = _views.where((v) => !v.hasBaseline).length;
    final hasBaseline = _views.any((v) => v.hasBaseline);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Palette.ink,
        title: Text(asset.name),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (v) async {
              final store = ServicesScope.of(context).store;
              if (v == 'rename') {
                final name = await _ask('Rename', asset.name);
                if (name != null) {
                  await store.updateAsset(asset.id, name: name);
                  await _load();
                }
              } else {
                await _deleteAsset();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'rename', child: Text('Rename')),
              PopupMenuItem(value: 'delete', child: Text('Delete asset')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('BASELINE PHOTOS', style: labelStyle),
                      ),
                      TextButton.icon(
                        onPressed: _addView,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add view'),
                      ),
                    ],
                  ),
                  SizedBox(
                    height: 132,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final v in _views)
                          _ViewTile(v, onTap: () => _viewTapped(v)),
                      ],
                    ),
                  ),
                  if (missing > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: OutlinedButton.icon(
                        onPressed: _takeMissing,
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: Text(
                          'Photograph $missing missing ${missing == 1 ? 'view' : 'views'}',
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                  const Text('INSPECTIONS', style: labelStyle),
                  const SizedBox(height: 4),
                  if (_inspections.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'None yet. Take baseline photos, then start an inspection.',
                        style: TextStyle(color: Palette.muted),
                      ),
                    ),
                  for (final i in _inspections)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(i.label),
                      subtitle: Text(
                        '${longDate(i.startedAt)}${i.inspector.isEmpty ? '' : '  ·  ${i.inspector}'}',
                        style: const TextStyle(color: Palette.muted),
                      ),
                      trailing: i.isComplete
                          ? const Icon(
                              Icons.verified_outlined,
                              color: Palette.good,
                            )
                          : const Text(
                              'In progress',
                              style: TextStyle(color: Palette.signal),
                            ),
                      onTap: () => _openInspection(i),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  onPressed: hasBaseline ? _newInspection : null,
                  icon: const Icon(Icons.fact_check_outlined),
                  label: Text(
                    hasBaseline
                        ? 'New inspection'
                        : 'Take a baseline photo first',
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

class _ViewTile extends StatelessWidget {
  const _ViewTile(this.view, {required this.onTap});

  final Viewpoint view;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label:
          '${view.name}, ${view.hasBaseline ? 'baseline taken' : 'no baseline yet'}',
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: 112,
          margin: const EdgeInsets.only(right: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: 112,
                  height: 96,
                  child: view.hasBaseline
                      ? Image.file(
                          File(view.photoPath!),
                          fit: BoxFit.cover,
                          cacheWidth: 300,
                        )
                      : const ColoredBox(
                          color: Palette.panel,
                          child: Icon(
                            Icons.add_a_photo_outlined,
                            color: Palette.signal,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 4),
              Text(view.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ),
    );
  }
}
