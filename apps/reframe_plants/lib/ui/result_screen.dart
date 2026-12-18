import 'dart:io';

import 'package:flutter/material.dart';
import 'package:reframe_camera/reframe_camera.dart';

import 'format.dart';
import 'theme.dart';

/// What the user chooses after seeing a new photo.
enum ResultAction { save, retake, discard }

/// A photo with its growth measurement. Used to review a new photo (with
/// [onSave] and [onRetake]) and to look at a saved one (with [onDelete]).
class ResultScreen extends StatefulWidget {
  const ResultScreen({
    super.key,
    required this.photoPath,
    required this.takenAt,
    required this.status,
    this.changePercent,
    this.newPercent,
    this.lostPercent,
    this.changeImagePath,
    this.isReference = false,
    this.onSave,
    this.onRetake,
    this.onDelete,
  });

  final String photoPath;
  final DateTime takenAt;
  final GrowthStatus? status;
  final double? changePercent;
  final double? newPercent;
  final double? lostPercent;
  final String? changeImagePath;
  final bool isReference;
  final VoidCallback? onSave;
  final VoidCallback? onRetake;
  final VoidCallback? onDelete;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  bool _showChange = true;

  bool get _measured =>
      widget.status == GrowthStatus.ok && widget.changePercent != null;

  @override
  Widget build(BuildContext context) {
    final reviewing = widget.onSave != null;
    final overlay = widget.changeImagePath;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Palette.ink,
        title: Text(
          widget.isReference ? 'Reference photo' : shortDate(widget.takenAt),
        ),
        actions: [
          if (widget.onDelete != null)
            IconButton(
              tooltip: 'Delete photo',
              icon: const Icon(Icons.delete_outline),
              onPressed: widget.onDelete,
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: InteractiveViewer(
                child: Center(
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Image.file(File(widget.photoPath)),
                      if (_showChange && overlay != null && _measured)
                        Positioned.fill(
                          child: Image.file(
                            File(overlay),
                            fit: BoxFit.fill,
                            filterQuality: FilterQuality.low,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (overlay != null && _measured)
              SwitchListTile(
                dense: true,
                title: const Text('Show what changed'),
                subtitle: const Text(
                  'Green: new growth. Red: lost.',
                  style: TextStyle(color: Palette.muted),
                ),
                value: _showChange,
                onChanged: (v) => setState(() => _showChange = v),
              ),
            _summary(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              child: reviewing ? _reviewButtons() : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summary() {
    if (widget.isReference) {
      return const _Message(
        'Every later photo is compared with this one.',
        Palette.muted,
      );
    }
    if (_measured) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('PLANT AREA', style: labelStyle),
                Text(
                  signed(widget.changePercent!),
                  style: TextStyle(
                    fontSize: 44,
                    fontWeight: FontWeight.w300,
                    fontFeatures: digits,
                    color: widget.changePercent! > 0.5
                        ? Palette.good
                        : widget.changePercent! < -0.5
                        ? Palette.alert
                        : Palette.paper,
                  ),
                ),
              ],
            ),
            const Spacer(),
            _Figure('NEW', widget.newPercent, Palette.good),
            const SizedBox(width: 24),
            _Figure('LOST', widget.lostPercent, Palette.alert),
          ],
        ),
      );
    }
    return switch (widget.status) {
      GrowthStatus.notAligned => const _Message(
        'This does not look like the same spot as the reference, so it '
        'could not be measured. Retake it from the reference position.',
        Palette.signal,
      ),
      GrowthStatus.noPlant => const _Message(
        'No green plant material was found in the reference photo.',
        Palette.signal,
      ),
      _ => const _Message('Not measured.', Palette.muted),
    };
  }

  Widget _reviewButtons() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: widget.onRetake,
                child: const Text('Retake'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: widget.onSave,
                child: Text(_measured ? 'Save' : 'Save without measuring'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure(this.label, this.value, this.color);

  final String label;
  final double? value;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: labelStyle),
      Text(
        value == null ? '-' : '${value!.toStringAsFixed(1)}%',
        style: TextStyle(fontSize: 20, fontFeatures: digits, color: color),
      ),
    ],
  );
}

class _Message extends StatelessWidget {
  const _Message(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.fromLTRB(20, 8, 20, 4),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      border: Border(left: BorderSide(color: color, width: 4)),
      color: Palette.panel,
    ),
    child: Text(text),
  );
}
