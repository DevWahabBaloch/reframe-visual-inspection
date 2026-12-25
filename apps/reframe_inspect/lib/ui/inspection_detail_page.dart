import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/report_service.dart';
import '../data/services.dart';
import '../data/store.dart';
import 'format.dart';
import 'motion.dart';
import 'review_photo_page.dart';
import 'seal.dart';
import 'theme.dart';
import 'widgets.dart';

/// A finished, signed inspection: what was found, the evidence check, and the
/// report to share.
class InspectionDetailPage extends StatefulWidget {
  const InspectionDetailPage({
    super.key,
    required this.inspectionId,
    this.celebrate = false,
  });

  final int inspectionId;

  /// True when the inspection was signed just now.
  final bool celebrate;

  @override
  State<InspectionDetailPage> createState() => _InspectionDetailPageState();
}

class _InspectionDetailPageState extends State<InspectionDetailPage> {
  Inspection? _inspection;
  Asset? _asset;
  List<InspectionPhoto> _photos = const [];
  Verification? _verification;
  bool _loaded = false;
  bool _sharing = false;
  late bool _sealing = widget.celebrate;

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
    final photos = await store.photos(inspection.id);
    if (mounted) {
      setState(() {
        _inspection = inspection;
        _asset = asset;
        _photos = photos;
      });
    }
    final v = await store.verify(inspection.id);
    if (mounted) setState(() => _verification = v);
  }

  Future<void> _share() async {
    final services = ServicesScope.of(context);
    setState(() => _sharing = true);
    try {
      await shareReport(services, _inspection!, _asset!.name);
    } catch (e) {
      debugPrint('$e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The report could not be shared.')),
        );
      }
    }
    if (mounted) setState(() => _sharing = false);
    await _load();
  }

  Future<void> _delete() async {
    final store = ServicesScope.of(context).store;
    final navigator = Navigator.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this inspection?'),
        content: const Text(
          'The photos, signed record and report are removed from this phone. '
          'Copies you shared are not affected. This cannot be undone.',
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
    await store.deleteInspection(_inspection!);
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final i = _inspection;
    if (i == null) {
      // Hold the plain background so the seal can start without a flash.
      return Scaffold(
        appBar: AppBar(),
        body: widget.celebrate ? null : const Skeleton(),
      );
    }
    final c = context.colors;
    final confirmed = _photos.fold<int>(0, (n, p) => n + p.confirmed);
    final page = Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: 'Delete inspection',
            icon: const Icon(Icons.delete_outline),
            onPressed: _delete,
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
                  PageTitle(i.label, subtitle: _asset?.name ?? ''),
                  const SizedBox(height: Gap.xs),
                  Text(
                    '${longDate(i.completedAt ?? i.startedAt)}'
                    '${i.inspector.isEmpty ? '' : '  ·  ${i.inspector}'}',
                    style: context.type.bodySmall?.copyWith(
                      fontFeatures: digits,
                    ),
                  ),
                  const SizedBox(height: Gap.l),
                  _evidence(_verification),
                  const SizedBox(height: Gap.s),
                  Row(
                    children: [
                      Expanded(child: _Stat('Photos', _photos.length)),
                      const SizedBox(width: Gap.s),
                      Expanded(
                        child: _Stat(
                          'Changes marked',
                          confirmed,
                          color: confirmed > 0 ? c.alert : c.good,
                        ),
                      ),
                    ],
                  ),
                  if (i.notes.isNotEmpty) ...[
                    const SectionTitle('Notes'),
                    Text(i.notes, style: context.type.bodyMedium),
                  ],
                  const SectionTitle('Photos'),
                  for (final (n, p) in _photos.indexed)
                    Reveal(index: n, child: _photo(i, p)),
                ],
              ),
            ),
            BottomActions(
              children: [
                PressScale(
                  enabled: !_sharing,
                  child: FilledButton.icon(
                    onPressed: _sharing ? null : _share,
                    icon: const Icon(Icons.ios_share),
                    label: Text(
                      _sharing
                          ? 'Preparing the report...'
                          : 'Share report (PDF)',
                    ),
                  ),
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
        if (_sealing && _photos.isNotEmpty)
          Positioned.fill(
            child: Material(
              type: MaterialType.transparency,
              child: SealMoment(
                photos: [for (final p in _photos) p.path],
                fingerprint: i.manifestSha256 ?? '',
                onDone: () {
                  if (mounted) setState(() => _sealing = false);
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _photo(Inspection i, InspectionPhoto p) {
    final c = context.colors;
    final (String text, Color color, IconData icon) = switch (p.comparison) {
      Comparison.compared =>
        p.confirmed == 0
            ? ('No changes marked', c.good, Icons.check_circle_outline)
            : ('${p.confirmed} marked', c.alert, Icons.flag_outlined),
      Comparison.notAligned => (
        'Did not match the baseline',
        c.attention,
        Icons.crop_free,
      ),
      Comparison.failed => ('Not compared', c.attention, Icons.error_outline),
      Comparison.none => ('No baseline', c.muted, Icons.remove_circle_outline),
    };
    return Tile(
      onTap: () => Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => ReviewPhotoPage(
            inspectionId: i.id,
            photoId: p.id,
            readOnly: true,
            previewPath: p.path,
          ),
        ),
      ),
      child: Row(
        children: [
          PhotoThumb(
            path: p.path,
            size: 64,
            mark: color,
            heroTag: 'photo-${p.id}',
          ),
          const SizedBox(width: Gap.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.viewpointName, style: context.type.titleMedium),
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

  Widget _evidence(Verification? v) {
    final c = context.colors;
    final (String title, String? body, Color color, IconData icon) = v == null
        ? ('Checking the evidence...', null, c.muted, Icons.hourglass_empty)
        : v.ok
        ? (
            'Evidence intact',
            'The signature is valid and every photo matches the hash recorded '
                'when this was signed.',
            c.good,
            Icons.verified_outlined,
          )
        : (
            'Evidence does not check out',
            [
              if (!v.signatureValid) 'The signature is not valid.',
              if (!v.manifestIntact) 'The signed record was changed.',
              if (v.changedFiles.isNotEmpty)
                '${v.changedFiles.length} photo(s) were changed.',
              if (v.missingFiles.isNotEmpty)
                '${v.missingFiles.length} photo(s) are missing.',
            ].join(' '),
            c.alert,
            Icons.gpp_bad_outlined,
          );
    return Notice(
      color: color,
      icon: icon,
      title: title,
      body: body,
      action: v == null
          ? null
          : TextButton(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                alignment: Alignment.centerLeft,
              ),
              onPressed: () {
                Haptics.select();
                setState(() => _verification = null);
                _load();
              },
              child: const Text('Check the evidence again'),
            ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, {this.color});

  final String label;
  final int value;
  final Color? color;

  @override
  Widget build(BuildContext context) => Tile(
    padding: const EdgeInsets.all(Gap.l),
    child: SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$value',
            style: context.type.displaySmall?.copyWith(
              color: color,
              fontFeatures: digits,
            ),
          ),
          Text(label, style: context.type.bodySmall),
        ],
      ),
    ),
  );
}
