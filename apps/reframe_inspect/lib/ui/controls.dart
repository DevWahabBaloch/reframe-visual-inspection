import 'package:flutter/material.dart';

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
