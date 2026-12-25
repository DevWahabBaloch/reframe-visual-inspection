import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/services.dart';
import 'asset_page.dart';
import 'format.dart';
import 'new_asset_page.dart';
import 'settings_page.dart';
import 'motion.dart';
import 'theme.dart';
import 'widgets.dart';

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
    final preview = _assets?.where((a) => a.asset.id == id).firstOrNull;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AssetPage(assetId: id, preview: preview),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final assets = _assets;
    final c = context.colors;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.screen, Gap.m, Gap.s, 0),
              child: Row(
                children: [
                  CustomPaint(
                    painter: BracketPainter(
                      color: c.attentionFill,
                      arm: 6,
                      radius: 3,
                    ),
                    child: const SizedBox.square(dimension: 18),
                  ),
                  const SizedBox(width: Gap.s),
                  Expanded(
                    child: Text('Reframe', style: context.type.titleSmall),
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
            const Padding(
              padding: EdgeInsets.fromLTRB(
                Gap.screen,
                Gap.s,
                Gap.screen,
                Gap.s,
              ),
              child: PageTitle('Your assets'),
            ),
            Expanded(
              child: assets == null
                  ? const Skeleton(height: 92)
                  : assets.isEmpty
                  ? const _Empty()
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(
                        Gap.screen,
                        Gap.s,
                        Gap.screen,
                        Gap.s,
                      ),
                      itemCount: assets.length,
                      itemBuilder: (_, i) => Reveal(
                        key: ValueKey(assets[i].asset.id),
                        index: i,
                        child: _Row(
                          assets[i],
                          onTap: () => _open(assets[i].asset.id),
                        ),
                      ),
                    ),
            ),
            BottomActions(
              children: [
                PressScale(
                  child: FilledButton.icon(
                    onPressed: assets == null ? null : _add,
                    icon: const Icon(Icons.add),
                    label: const Text('Add an asset'),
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

class _Row extends StatelessWidget {
  const _Row(this.summary, {required this.onTap});

  final AssetSummary summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final c = context.colors;
    final setUp = s.baselineCount >= s.viewpoints;
    final (String text, Color color, IconData icon) = !setUp
        ? (
            '${s.baselineCount} of ${s.viewpoints} baseline photos',
            c.attention,
            Icons.crop_free,
          )
        : s.inspectionCount == 0
        ? ('Ready to inspect', c.good, Icons.check_circle_outline)
        : (
            '${s.inspectionCount} ${s.inspectionCount == 1 ? 'inspection' : 'inspections'}'
                '  ·  ${ago(s.lastInspection!)}',
            c.muted,
            Icons.history,
          );
    return Tile(
      onTap: onTap,
      child: Row(
        children: [
          PhotoThumb(
            path: s.coverPath,
            size: 68,
            mark: setUp ? c.line : c.attentionFill,
            heroTag: 'asset-${s.asset.id}',
          ),
          const SizedBox(width: Gap.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.asset.name,
                  style: context.type.titleMedium,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: Gap.xs),
                Status(text, color: color, icon: icon),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: c.muted),
        ],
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
    return SingleChildScrollView(
      padding: const EdgeInsets.all(Gap.screen),
      child: Column(
        children: [
          const SizedBox(height: Gap.l),
          const Framed(Icons.local_shipping_outlined),
          const SizedBox(height: Gap.xxl),
          for (final (i, step) in steps.indexed)
            Reveal(
              index: i + 2,
              child: Padding(
                padding: const EdgeInsets.only(bottom: Gap.l),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 13,
                      backgroundColor: context.colors.raised,
                      child: Text(
                        '${i + 1}',
                        style: context.type.labelMedium?.copyWith(
                          fontFeatures: digits,
                        ),
                      ),
                    ),
                    const SizedBox(width: Gap.m),
                    Expanded(child: Text(step, style: context.type.bodyMedium)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
