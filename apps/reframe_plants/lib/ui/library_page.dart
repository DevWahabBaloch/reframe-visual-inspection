import 'dart:io';

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/services.dart';
import 'format.dart';
import 'new_plant_page.dart';
import 'plant_page.dart';
import 'theme.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  List<PlantSummary>? _plants;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_plants == null) _load();
  }

  Future<void> _load() async {
    final plants = await ServicesScope.of(context).store.summaries();
    if (mounted) setState(() => _plants = plants);
  }

  Future<void> _add() async {
    final id = await Navigator.of(
      context,
    ).push<int>(MaterialPageRoute(builder: (_) => const NewPlantPage()));
    await _load();
    if (id != null && mounted) await _open(id);
  }

  Future<void> _open(int id) async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => PlantPage(plantId: id)));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final plants = _plants;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('REFRAME PLANTS', style: labelStyle),
                  SizedBox(height: 4),
                  Text(
                    'Your plants',
                    style: TextStyle(fontSize: 32, fontWeight: FontWeight.w300),
                  ),
                ],
              ),
            ),
            Expanded(
              child: plants == null
                  ? const SizedBox.shrink()
                  : plants.isEmpty
                  ? const _Empty()
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                      itemCount: plants.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, color: Palette.line),
                      itemBuilder: (_, i) => _Row(
                        plants[i],
                        onTap: () => _open(plants[i].plant.id),
                      ),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  onPressed: plants == null ? null : _add,
                  icon: const Icon(Icons.add),
                  label: const Text('Add a plant'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.summary, {required this.onTap});

  final PlantSummary summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final latest = summary.latest;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.file(
                File(latest.path),
                width: 64,
                height: 64,
                fit: BoxFit.cover,
                cacheWidth: 200,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    summary.plant.name,
                    style: const TextStyle(fontSize: 17),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${summary.photoCount} '
                    '${summary.photoCount == 1 ? 'photo' : 'photos'}'
                    '  ·  ${ago(latest.takenAt)}',
                    style: const TextStyle(color: Palette.muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            if (latest.measured)
              Text(
                signed(latest.changePercent!),
                style: TextStyle(
                  fontSize: 18,
                  fontFeatures: digits,
                  color: latest.changePercent! >= 0
                      ? Palette.good
                      : Palette.alert,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    const steps = [
      'Take a first photo of your plant.',
      'Come back later. The camera shows how to stand and hold the phone '
          'to match it.',
      'See how much the plant has grown.',
    ];
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          for (final (i, step) in steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 36,
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w300,
                        color: Palette.signal,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(step, style: const TextStyle(fontSize: 16)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
