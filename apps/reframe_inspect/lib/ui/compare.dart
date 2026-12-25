import 'dart:io';

import 'package:flutter/material.dart';

import 'motion.dart';
import 'theme.dart';

/// Lays the baseline over today's photo, split by a handle to drag: baseline
/// on the left, now on the right. Place it where it exactly covers the photo.
class CompareSlider extends StatefulWidget {
  const CompareSlider({super.key, required this.baselinePath});

  final String baselinePath;

  @override
  State<CompareSlider> createState() => _CompareSliderState();
}

class _CompareSliderState extends State<CompareSlider>
    with SingleTickerProviderStateMixin {
  late final _split = AnimationController(vsync: this, value: 0.5);
  bool _introduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_introduced) return;
    _introduced = true;
    // Sweep in once from the right, which shows what the handle does.
    if (!reduceMotion(context)) {
      _split.value = 0.92;
      _split.animateTo(
        0.5,
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _split.dispose();
    super.dispose();
  }

  void _move(double value) {
    final next = value.clamp(0.0, 1.0);
    if ((next == 0 || next == 1) && next != _split.value) Haptics.select();
    _split.value = next;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => AnimatedBuilder(
      animation: _split,
      builder: (context, _) {
        final x = box.maxWidth * _split.value;
        return Semantics(
          slider: true,
          label: 'Compare with baseline',
          value: '${(_split.value * 100).round()}% baseline',
          increasedValue: 'More baseline',
          decreasedValue: 'More of today',
          onIncrease: () => _move(_split.value + 0.25),
          onDecrease: () => _move(_split.value - 0.25),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _move(d.localPosition.dx / box.maxWidth),
            onHorizontalDragUpdate: (d) =>
                _move(d.localPosition.dx / box.maxWidth),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipRect(
                  clipper: _Left(_split.value),
                  child: Image.file(
                    File(widget.baselinePath),
                    fit: BoxFit.cover,
                    cacheWidth: 1400,
                  ),
                ),
                const Positioned(left: 8, top: 8, child: _Tag('Baseline')),
                const Positioned(right: 8, top: 8, child: _Tag('Now')),
                Positioned(
                  left: x - 1,
                  top: 0,
                  bottom: 0,
                  width: 2,
                  child: const ColoredBox(color: Colors.white),
                ),
                Positioned(
                  left: (x - 22).clamp(0.0, box.maxWidth - 44),
                  // Low down, so it does not hide what is being compared.
                  top: box.maxHeight - 60,
                  child: const CircleAvatar(
                    radius: 22,
                    backgroundColor: Colors.white,
                    child: Icon(Icons.code, size: 22, color: Colors.black),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _Left extends CustomClipper<Rect> {
  const _Left(this.fraction);

  final double fraction;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * fraction, size.height);

  @override
  bool shouldReclip(_Left old) => old.fraction != fraction;
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: Gap.s, vertical: Gap.xs),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.7),
      borderRadius: BorderRadius.circular(Corners.thumb),
    ),
    child: Text(
      text,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
