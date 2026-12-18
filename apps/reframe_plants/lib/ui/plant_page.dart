import 'dart:io';

import 'package:flutter/material.dart';
import 'package:reframe_camera/reframe_camera.dart';

import '../data/models.dart';
import '../data/services.dart';
import 'capture_screen.dart';
import 'format.dart';
import 'growth_chart.dart';
import 'result_screen.dart';
import 'theme.dart';

class PlantPage extends StatefulWidget {
  const PlantPage({super.key, required this.plantId});

  final int plantId;

  @override
  State<PlantPage> createState() => _PlantPageState();
}

class _PlantPageState extends State<PlantPage> {
  Plant? _plant;
  List<PlantPhoto> _photos = const [];
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_plant == null) _load();
  }

  Future<void> _load() async {
    final store = ServicesScope.of(context).store;
    final plant = await store.plant(widget.plantId);
    final photos = await store.photos(widget.plantId);
    if (mounted) {
      setState(() {
        _plant = plant;
        _photos = photos;
      });
    }
  }

  PlantPhoto get _reference =>
      _photos.firstWhere((p) => p.id == _plant!.referencePhotoId);

  void _snack(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _photograph() async {
    final services = ServicesScope.of(context);
    final navigator = Navigator.of(context);
    final plant = _plant!;
    while (mounted) {
      final captured = await navigator.push<CaptureResult>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => CaptureScreen(
            title: 'Line up with the reference, then take the photo',
            referencePath: _reference.path,
          ),
        ),
      );
      if (captured == null || !mounted) return;

      setState(() => _busy = true);
      final stamp = DateTime.now();
      final changePath =
          '${services.store.plantDirectory(plant.id).path}/'
          'change_${stamp.millisecondsSinceEpoch}.png';
      GrowthReading? growth;
      try {
        growth = await services.vision.compareGrowth(
          referencePath: _reference.path,
          currentPath: captured.path,
          changeImagePath: changePath,
        );
      } catch (e) {
        debugPrint('$e');
        if (mounted) _snack('That photo could not be measured.');
      }
      if (!mounted) return;
      setState(() => _busy = false);

      var retake = false;
      var save = false;
      await navigator.push<void>(
        MaterialPageRoute(
          builder: (context) => ResultScreen(
            photoPath: captured.path,
            takenAt: stamp,
            status: growth?.status,
            changePercent: growth?.changePercent,
            newPercent: growth?.newPercent,
            lostPercent: growth?.lostPercent,
            changeImagePath: growth?.changeImagePath,
            onSave: () {
              save = true;
              Navigator.of(context).pop();
            },
            onRetake: () {
              retake = true;
              Navigator.of(context).pop();
            },
          ),
        ),
      );
      if (save) {
        await services.store.addPhoto(
          plantId: plant.id,
          sourcePath: captured.path,
          width: captured.width,
          height: captured.height,
          takenAt: stamp,
          growth: growth,
        );
        await _load();
      }
      _discard(captured.path, growth?.changeImagePath);
      if (!retake) return;
    }
  }

  /// Removes the camera's copy, and the change picture if it was not kept.
  void _discard(String photo, String? change) {
    for (final path in [photo, change]) {
      if (path != null && File(path).existsSync()) {
        try {
          File(path).deleteSync();
        } catch (_) {}
      }
    }
  }

  Future<void> _open(PlantPhoto photo) async {
    final store = ServicesScope.of(context).store;
    final isReference = photo.id == _plant!.referencePhotoId;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => ResultScreen(
          photoPath: photo.path,
          takenAt: photo.takenAt,
          status: photo.status,
          changePercent: photo.changePercent,
          newPercent: photo.newPercent,
          lostPercent: photo.lostPercent,
          changeImagePath: photo.changeImagePath,
          isReference: isReference,
          onDelete: isReference
              ? null
              : () async {
                  final ok = await _confirm(
                    'Delete this photo?',
                    'It will be removed from the timeline and the chart.',
                    'Delete',
                  );
                  if (ok != true) return;
                  await store.deletePhoto(photo);
                  if (context.mounted) Navigator.of(context).pop();
                },
        ),
      ),
    );
    await _load();
  }

  Future<bool?> _confirm(String title, String body, String action) =>
      showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      );

  Future<void> _rename() async {
    final store = ServicesScope.of(context).store;
    final controller = TextEditingController(text: _plant!.name);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename'),
        content: TextField(controller: controller, autofocus: true),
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
    if (name == null || name.trim().isEmpty) return;
    await store.rename(widget.plantId, name);
    await _load();
  }

  Future<void> _delete() async {
    final store = ServicesScope.of(context).store;
    final navigator = Navigator.of(context);
    final ok = await _confirm(
      'Delete ${_plant!.name}?',
      'All ${_photos.length} photos and measurements are removed from this '
          'phone. This cannot be undone.',
      'Delete',
    );
    if (ok != true) return;
    await store.deletePlant(widget.plantId);
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final plant = _plant;
    if (plant == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final measured = _photos.where((p) => p.measured).toList();
    final latest = measured.isEmpty ? null : measured.last;
    final days = _photos.last.takenAt.difference(_photos.first.takenAt).inDays;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Palette.ink,
        title: Text(plant.name),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (v) => v == 'rename' ? _rename() : _delete(),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'rename', child: Text('Rename')),
              PopupMenuItem(value: 'delete', child: Text('Delete plant')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('PLANT AREA', style: labelStyle),
                          Text(
                            latest == null
                                ? '-'
                                : signed(latest.changePercent!),
                            style: TextStyle(
                              fontSize: 48,
                              fontWeight: FontWeight.w300,
                              fontFeatures: digits,
                              color: latest == null
                                  ? Palette.muted
                                  : latest.changePercent! >= 0
                                  ? Palette.good
                                  : Palette.alert,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Text(
                        '${_photos.length} photos\n'
                        '${days == 0 ? 'first day' : '$days days'}',
                        textAlign: TextAlign.end,
                        style: const TextStyle(color: Palette.muted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  GrowthChart(photos: _photos),
                  const SizedBox(height: 20),
                  const Text('TIMELINE', style: labelStyle),
                  const SizedBox(height: 8),
                  for (final photo in _photos.reversed) _row(photo),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  onPressed: _busy ? null : _photograph,
                  icon: _busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.photo_camera_outlined),
                  label: Text(_busy ? 'Measuring...' : 'Photograph now'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(PlantPhoto photo) {
    final isReference = photo.id == _plant!.referencePhotoId;
    final detail = isReference
        ? 'Reference'
        : photo.measured
        ? signed(photo.changePercent!)
        : photo.status == null
        ? 'Not measured'
        : 'Could not match';
    return InkWell(
      onTap: () => _open(photo),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Image.file(
                File(photo.path),
                width: 56,
                height: 56,
                fit: BoxFit.cover,
                cacheWidth: 160,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                '${shortDate(photo.takenAt)}  ·  ${ago(photo.takenAt)}',
              ),
            ),
            Text(
              detail,
              style: TextStyle(
                fontFeatures: digits,
                color: photo.measured && photo.changePercent! > 0
                    ? Palette.good
                    : Palette.muted,
              ),
            ),
            const Icon(Icons.chevron_right, color: Palette.muted),
          ],
        ),
      ),
    );
  }
}
