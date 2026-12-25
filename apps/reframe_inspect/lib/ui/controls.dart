import 'package:flutter/material.dart';

import 'motion.dart';
import 'theme.dart';

// Camera controls. The camera is always dark, whatever the system theme.
const _c = ReframeColors.dark;

/// A rounded tray that holds a row of choices.
class _Tray extends StatelessWidget {
  const _Tray({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(2),
    decoration: BoxDecoration(
      color: _c.surface,
      borderRadius: BorderRadius.circular(32),
    ),
    child: Row(mainAxisSize: MainAxisSize.min, children: children),
  );
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.selected,
    required this.onTap,
    this.width = 48,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final double width;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    enabled: onTap != null,
    child: InkWell(
      borderRadius: BorderRadius.circular(32),
      onTap: onTap == null
          ? null
          : () {
              Haptics.select();
              onTap!();
            },
      child: AnimatedContainer(
        duration: Motion.state,
        curve: Motion.ease,
        constraints: BoxConstraints(minWidth: width, minHeight: 44),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? _c.raised : Colors.transparent,
          borderRadius: BorderRadius.circular(32),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            fontFeatures: digits,
            color: selected ? _c.text : _c.muted,
          ),
        ),
      ),
    ),
  );
}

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
    if (steps.length < 2) return const SizedBox(height: 48);
    return _Tray(
      children: [
        for (final step in steps)
          _Choice(
            label: '${step < 1 ? step.toStringAsFixed(1) : step.toInt()}×',
            selected: (step - value).abs() < 0.01,
            onTap: () => onChanged(step),
          ),
      ],
    );
  }
}

/// Shutter with the automatic capture countdown drawn around it.
class Shutter extends StatefulWidget {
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
  State<Shutter> createState() => _ShutterState();
}

class _ShutterState extends State<Shutter> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    return Semantics(
      button: true,
      label: 'Take photo',
      enabled: enabled,
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onPressed,
        child: SizedBox.square(
          dimension: 80,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CircularProgressIndicator(
                value: widget.auto ? widget.progress : 0,
                strokeWidth: 4,
                strokeCap: StrokeCap.round,
                color: _c.good,
                backgroundColor: widget.color,
              ),
              Padding(
                padding: const EdgeInsets.all(8),
                child: AnimatedScale(
                  scale: _down ? 0.88 : 1,
                  duration: Motion.press,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: enabled ? _c.text : _c.line,
                    ),
                    child: widget.auto
                        ? Center(
                            child: Text(
                              'Auto',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: _c.bg,
                              ),
                            ),
                          )
                        : null,
                  ),
                ),
              ),
            ],
          ),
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
  Widget build(BuildContext context) => _Tray(
    children: [
      for (final (value, label) in const [(false, 'Manual'), (true, 'Auto')])
        _Choice(
          width: 88,
          label: label,
          selected: value == auto,
          onTap: onChanged == null ? null : () => onChanged!(value),
        ),
    ],
  );
}
