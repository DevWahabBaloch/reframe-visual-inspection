import 'dart:io';

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/report_service.dart';
import '../data/services.dart';
import '../data/store.dart';
import 'format.dart';
import 'review_photo_page.dart';
import 'theme.dart';

/// A finished, signed inspection: what was found, the evidence check, and the
/// report to share.
class InspectionDetailPage extends StatefulWidget {
  const InspectionDetailPage({super.key, required this.inspectionId});

  final int inspectionId;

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
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final confirmed = _photos.fold<int>(0, (n, p) => n + p.confirmed);
    final v = _verification;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Palette.ink,
        title: Text(i.label),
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
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                children: [
                  Text(
                    _asset?.name ?? '',
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w300,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${longDate(i.completedAt ?? i.startedAt)}'
                    '${i.inspector.isEmpty ? '' : '  ·  ${i.inspector}'}',
                    style: const TextStyle(color: Palette.muted),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      _Stat('PHOTOS', '${_photos.length}'),
                      const SizedBox(width: 32),
                      _Stat(
                        'CHANGES MARKED',
                        '$confirmed',
                        color: confirmed > 0 ? Palette.alert : Palette.good,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _evidence(v),
                  if (i.notes.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const Text('NOTES', style: labelStyle),
                    const SizedBox(height: 4),
                    Text(i.notes),
                  ],
                  const SizedBox(height: 20),
                  const Text('PHOTOS', style: labelStyle),
                  const SizedBox(height: 4),
                  for (final p in _photos)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Image.file(
                          File(p.path),
                          width: 56,
                          height: 56,
                          fit: BoxFit.cover,
                          cacheWidth: 160,
                        ),
                      ),
                      title: Text(p.viewpointName),
                      subtitle: Text(
                        switch (p.comparison) {
                          Comparison.compared =>
                            p.confirmed == 0
                                ? 'No changes marked'
                                : '${p.confirmed} marked',
                          Comparison.notAligned => 'Did not match the baseline',
                          Comparison.failed => 'Not compared',
                          Comparison.none => 'No baseline',
                        },
                        style: TextStyle(
                          color: p.confirmed > 0
                              ? Palette.alert
                              : Palette.muted,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right,
                        color: Palette.muted,
                      ),
                      onTap: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => ReviewPhotoPage(
                            inspectionId: i.id,
                            photoId: p.id,
                            readOnly: true,
                          ),
                        ),
                      ),
                    ),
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
                      onPressed: _sharing ? null : _share,
                      icon: const Icon(Icons.ios_share),
                      label: Text(
                        _sharing
                            ? 'Preparing the report...'
                            : 'Share report (PDF)',
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _load,
                    child: const Text('Check the evidence again'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _evidence(Verification? v) {
    final (String title, String body, Color color) = v == null
        ? ('Checking the evidence...', '', Palette.muted)
        : v.ok
        ? (
            'Evidence intact',
            'The signature is valid and every photo matches the hash recorded '
                'when this was signed.',
            Palette.good,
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
            Palette.alert,
          );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Palette.panel,
        border: Border(left: BorderSide(color: color, width: 4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(color: color, fontSize: 15)),
          if (body.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(body, style: const TextStyle(fontSize: 13)),
          ],
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, {this.color = Palette.paper});

  final String label, value;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: labelStyle),
      Text(
        value,
        style: TextStyle(
          fontSize: 36,
          fontWeight: FontWeight.w300,
          fontFeatures: digits,
          color: color,
        ),
      ),
    ],
  );
}
