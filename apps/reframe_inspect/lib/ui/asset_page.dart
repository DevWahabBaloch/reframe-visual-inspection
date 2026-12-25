import 'dart:io';

import 'package:flutter/material.dart';
import 'package:reframe_camera/reframe_camera.dart';

import '../data/models.dart';
import '../data/services.dart';
import 'capture_screen.dart';
import 'format.dart';
import 'inspection_detail_page.dart';
import 'inspection_page.dart';
import 'motion.dart';
import 'theme.dart';
import 'widgets.dart';

class AssetPage extends StatefulWidget {
  const AssetPage({super.key, required this.assetId, this.preview});

  final int assetId;

  /// What the list already knows, shown while the rest loads.
  final AssetSummary? preview;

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
    final action = await showChoices<String>(
      context,
      title: view.name,
      destructive: 'delete',
      choices: const [
        (
          'retake',
          Icons.photo_camera_outlined,
          'Retake baseline',
          'Later inspections compare with the new photo',
        ),
        ('rename', Icons.edit_outlined, 'Rename view', null),
        ('delete', Icons.delete_outline, 'Remove view', null),
      ],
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
    const icons = [
      Icons.logout,
      Icons.login,
      Icons.event_repeat_outlined,
      Icons.report_outlined,
    ];
    final label = await showChoices<String>(
      context,
      title: 'What kind of inspection?',
      choices: [for (final (i, l) in labels.indexed) (l, icons[i], l, null)],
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
            style: TextButton.styleFrom(foregroundColor: context.colors.alert),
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
    final c = context.colors;
    final name = asset?.name ?? widget.preview?.asset.name ?? '';
    final kind = asset?.kind ?? widget.preview?.asset.kind ?? '';
    final cover = asset == null
        ? widget.preview?.coverPath
        : _views.where((v) => v.hasBaseline).firstOrNull?.photoPath;
    final missing = _views.where((v) => !v.hasBaseline).length;
    final hasBaseline = _views.any((v) => v.hasBaseline);
    final header = Row(
      children: [
        PhotoThumb(
          path: cover,
          size: 72,
          mark: c.attentionFill,
          heroTag: 'asset-${widget.assetId}',
        ),
        const SizedBox(width: Gap.m),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(name, style: context.type.headlineSmall),
              ),
              if (kind.isNotEmpty) Text(kind, style: context.type.bodySmall),
            ],
          ),
        ),
      ],
    );
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (asset != null)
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
                padding: const EdgeInsets.fromLTRB(
                  Gap.screen,
                  Gap.xs,
                  Gap.screen,
                  Gap.l,
                ),
                children: [
                  header,
                  if (asset == null)
                    const SizedBox(height: 360, child: Skeleton())
                  else ...[
                    SectionTitle(
                      'Baseline photos',
                      trailing: TextButton.icon(
                        onPressed: _addView,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add view'),
                      ),
                    ),
                    SizedBox(
                      height: 128 + MediaQuery.textScalerOf(context).scale(24),
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        clipBehavior: Clip.none,
                        children: [
                          for (final (i, v) in _views.indexed)
                            Reveal(
                              key: ValueKey(v.id),
                              index: i,
                              child: _ViewTile(v, onTap: () => _viewTapped(v)),
                            ),
                        ],
                      ),
                    ),
                    if (missing > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: Gap.m),
                        child: OutlinedButton.icon(
                          onPressed: _takeMissing,
                          icon: const Icon(Icons.photo_camera_outlined),
                          label: Text(
                            'Photograph $missing missing ${missing == 1 ? 'view' : 'views'}',
                          ),
                        ),
                      ),
                    const SectionTitle('Inspections'),
                    if (_inspections.isEmpty)
                      Tile(
                        padding: const EdgeInsets.all(Gap.l),
                        child: Row(
                          children: [
                            Icon(Icons.fact_check_outlined, color: c.muted),
                            const SizedBox(width: Gap.m),
                            Expanded(
                              child: Text(
                                'None yet. Take baseline photos, then start an inspection.',
                                style: context.type.bodyMedium?.copyWith(
                                  color: c.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    for (final (n, i) in _inspections.indexed)
                      Reveal(
                        key: ValueKey('inspection-${i.id}'),
                        index: n + 2,
                        child: _InspectionTile(
                          i,
                          onTap: () => _openInspection(i),
                        ),
                      ),
                  ],
                ],
              ),
            ),
            BottomActions(
              children: [
                PressScale(
                  enabled: hasBaseline,
                  child: FilledButton.icon(
                    onPressed: hasBaseline ? _newInspection : null,
                    icon: const Icon(Icons.fact_check_outlined),
                    label: Text(
                      hasBaseline || asset == null
                          ? 'New inspection'
                          : 'Take a baseline photo first',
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

class _InspectionTile extends StatelessWidget {
  const _InspectionTile(this.inspection, {required this.onTap});

  final Inspection inspection;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final i = inspection;
    final c = context.colors;
    return Tile(
      onTap: onTap,
      padding: const EdgeInsets.all(Gap.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(i.label, style: context.type.titleMedium)),
              i.isComplete
                  ? Status(
                      'Signed',
                      color: c.good,
                      icon: Icons.verified_outlined,
                    )
                  : Status(
                      'In progress',
                      color: c.attention,
                      icon: Icons.timelapse,
                    ),
            ],
          ),
          const SizedBox(height: Gap.xs),
          Text(
            '${longDate(i.startedAt)}${i.inspector.isEmpty ? '' : '  ·  ${i.inspector}'}',
            style: context.type.bodySmall?.copyWith(fontFeatures: digits),
          ),
        ],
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
    final c = context.colors;
    return Semantics(
      button: true,
      label:
          '${view.name}, ${view.hasBaseline ? 'baseline taken' : 'no baseline yet'}',
      child: PressScale(
        child: InkWell(
          borderRadius: BorderRadius.circular(Corners.card),
          onTap: onTap,
          child: Container(
            width: 120,
            margin: const EdgeInsets.only(right: Gap.s),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PhotoThumb(
                  path: view.photoPath,
                  size: 120,
                  mark: view.hasBaseline ? c.line : c.attentionFill,
                ),
                const SizedBox(height: Gap.xs),
                Text(
                  view.name,
                  style: context.type.labelMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
