import 'dart:io';

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/services.dart';
import 'asset_page.dart';
import 'format.dart';
import 'new_asset_page.dart';
import 'settings_page.dart';
import 'theme.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<AssetSummary>? _assets;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_assets == null) _load();
  }

  Future<void> _load() async {
    final assets = await ServicesScope.of(context).store.assets();
    if (mounted) setState(() => _assets = assets);
  }

  Future<void> _add() async {
    final id = await Navigator.of(
      context,
    ).push<int>(MaterialPageRoute(builder: (_) => const NewAssetPage()));
    await _load();
    if (id != null && mounted) await _open(id);
  }

  Future<void> _open(int id) async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => AssetPage(assetId: id)));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final assets = _assets;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('REFRAME', style: labelStyle),
                        SizedBox(height: 4),
                        Text(
                          'Your assets',
                          style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w300,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Settings',
                    icon: const Icon(Icons.settings_outlined),
                    onPressed: () async {
                      await Navigator.of(context).push<void>(
                        MaterialPageRoute(builder: (_) => const SettingsPage()),
                      );
                      await _load();
                    },
                  ),
                ],
              ),
            ),
            Expanded(
              child: assets == null
                  ? const SizedBox.shrink()
                  : assets.isEmpty
                  ? const _Empty()
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                      itemCount: assets.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, color: Palette.line),
                      itemBuilder: (_, i) => _Row(
                        assets[i],
                        onTap: () => _open(assets[i].asset.id),
                      ),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  onPressed: assets == null ? null : _add,
                  icon: const Icon(Icons.add),
                  label: const Text('Add an asset'),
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

  final AssetSummary summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final status = s.baselineCount < s.viewpoints
        ? '${s.baselineCount} of ${s.viewpoints} baseline photos'
        : s.inspectionCount == 0
        ? 'Ready to inspect'
        : '${s.inspectionCount} ${s.inspectionCount == 1 ? 'inspection' : 'inspections'}'
              '  ·  ${ago(s.lastInspection!)}';
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox.square(
                dimension: 64,
                child: s.coverPath == null
                    ? const ColoredBox(
                        color: Palette.panel,
                        child: Icon(
                          Icons.directions_car_outlined,
                          color: Palette.muted,
                        ),
                      )
                    : Image.file(
                        File(s.coverPath!),
                        fit: BoxFit.cover,
                        cacheWidth: 200,
                      ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.asset.name,
                    style: const TextStyle(fontSize: 17),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    status,
                    style: const TextStyle(color: Palette.muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Palette.muted),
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
      'Add a vehicle or piece of equipment.',
      'Take a baseline photo of each side.',
      'Inspect it whenever you need. The app lines up each photo and marks what '
          'looks different.',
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
