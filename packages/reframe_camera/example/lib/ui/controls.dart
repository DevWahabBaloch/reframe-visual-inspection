import 'dart:io';

import 'package:flutter/material.dart';
import 'package:reframe_camera/reframe_camera.dart';

import 'theme.dart';

/// Fixed zoom steps within what the camera offers.
class ZoomSteps extends StatelessWidget {
  const ZoomSteps({
    super.key,
    required this.min,
    required this.max,
    required this.value,
    required this.onChanged,
  });

  final double min;
  final double max;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final steps = <double>[
      if (min < 0.95) min,
      for (final step in const [1.0, 2.0, 4.0])
        if (step >= min && step <= max) step,
    ];
    if (steps.length < 2) return const SizedBox(height: 36);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final step in steps)
          Semantics(
            button: true,
            selected: (step - value).abs() < 0.01,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => onChanged(step),
              child: SizedBox.square(
                dimension: 44,
                child: Center(
                  child: Text(
                    '${step < 1 ? step.toStringAsFixed(1) : step.toInt()}×',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      fontFeatures: digits,
                      color: (step - value).abs() < 0.01
                          ? Palette.signal
                          : Palette.muted,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Shutter with the automatic capture countdown drawn around it.
class Shutter extends StatelessWidget {
  const Shutter({
    super.key,
    required this.onPressed,
    required this.progress,
    required this.auto,
    required this.color,
  });

  final VoidCallback? onPressed;
  final double progress;
  final bool auto;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Take photo',
      enabled: onPressed != null,
      child: GestureDetector(
        onTap: onPressed,
        child: SizedBox.square(
          dimension: 80,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CircularProgressIndicator(
                value: auto ? progress : 0,
                strokeWidth: 3,
                color: Palette.signal,
                backgroundColor: color,
              ),
              Padding(
                padding: const EdgeInsets.all(7),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: onPressed == null ? Palette.line : Palette.paper,
                  ),
                  child: auto
                      ? const Center(
                          child: Text(
                            'AUTO',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.4,
                              color: Palette.ink,
                            ),
                          ),
                        )
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The last photo; opens it for review.
class LastPhoto extends StatelessWidget {
  const LastPhoto({super.key, required this.path, required this.onTap});

  final String? path;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Last photo',
      child: InkWell(
        onTap: path == null ? null : onTap,
        child: Container(
          width: 56,
          height: 56,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Palette.panel,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Palette.line),
          ),
          child: path == null
              ? const Icon(Icons.photo_outlined, color: Palette.muted)
              : Image.file(File(path!), fit: BoxFit.cover, cacheWidth: 180),
        ),
      ),
    );
  }
}

/// Manual or automatic capture.
class ModeSwitch extends StatelessWidget {
  const ModeSwitch({super.key, required this.auto, required this.onChanged});

  final bool auto;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final (value, label) in const [(false, 'MANUAL'), (true, 'AUTO')])
          InkWell(
            onTap: onChanged == null ? null : () => onChanged!(value),
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              alignment: Alignment.center,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: labelStyle.copyWith(
                      color: value == auto ? Palette.paper : Palette.muted,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Container(
                    width: 16,
                    height: 2,
                    color: value == auto ? Palette.signal : Colors.transparent,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Settings chosen in the sheet.
class ViewSettings {
  const ViewSettings({
    this.diagnostics = false,
    this.ghost = 0.35,
    this.backend = CameraBackend.automatic,
  });

  final bool diagnostics;

  /// Opacity of the reference drawn over the live view.
  final double ghost;
  final CameraBackend backend;

  ViewSettings copyWith({
    bool? diagnostics,
    double? ghost,
    CameraBackend? backend,
  }) => ViewSettings(
    diagnostics: diagnostics ?? this.diagnostics,
    ghost: ghost ?? this.ghost,
    backend: backend ?? this.backend,
  );
}

class SettingsSheet extends StatefulWidget {
  const SettingsSheet({
    super.key,
    required this.initial,
    required this.showBackend,
    required this.onChanged,
  });

  final ViewSettings initial;
  final bool showBackend;
  final ValueChanged<ViewSettings> onChanged;

  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet> {
  late ViewSettings _settings = widget.initial;

  void _set(ViewSettings next) {
    setState(() => _settings = next);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('REFERENCE OVERLAY', style: labelStyle),
            Slider(
              value: _settings.ghost,
              max: 0.7,
              onChanged: (v) => _set(_settings.copyWith(ghost: v)),
            ),
            if (widget.showBackend) ...[
              const Text('CAMERA ENGINE', style: labelStyle),
              const SizedBox(height: 8),
              SegmentedButton<CameraBackend>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: CameraBackend.automatic,
                    label: Text('Auto'),
                  ),
                  ButtonSegment(
                    value: CameraBackend.cameraX,
                    label: Text('CameraX'),
                  ),
                  ButtonSegment(
                    value: CameraBackend.camera2,
                    label: Text('Camera2'),
                  ),
                ],
                selected: {_settings.backend},
                onSelectionChanged: (s) =>
                    _set(_settings.copyWith(backend: s.first)),
              ),
              const SizedBox(height: 8),
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Developer readout'),
              value: _settings.diagnostics,
              onChanged: (v) => _set(_settings.copyWith(diagnostics: v)),
            ),
          ],
        ),
      ),
    );
  }
}
