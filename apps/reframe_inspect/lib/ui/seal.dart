import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'motion.dart';
import 'theme.dart';
import 'widgets.dart';

/// The moment an inspection is signed: the photos gather, the record's
/// fingerprint resolves and a seal stamps down. Tap to skip.
class SealMoment extends StatefulWidget {
  const SealMoment({
    super.key,
    required this.photos,
    required this.fingerprint,
    required this.onDone,
  });

  final List<String> photos;

  /// Hex hash of the signed record.
  final String fingerprint;
  final VoidCallback onDone;

  @override
  State<SealMoment> createState() => _SealMomentState();
}

class _SealMomentState extends State<SealMoment>
    with SingleTickerProviderStateMixin {
  late final _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  bool _stamped = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _time.addListener(() {
      if (!_stamped && _time.value >= 0.62) {
        _stamped = true;
        Haptics.heavy();
      }
    });
    // With reduced motion, start at the finished picture and hold it briefly.
    if (reduceMotion(context)) _time.value = 0.66;
    _time.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  /// Progress of the part of the timeline between [a] and [b].
  double _part(double a, double b, [Curve curve = Motion.ease]) =>
      curve.transform(((_time.value - a) / (b - a)).clamp(0.0, 1.0));

  String _resolving(double t) {
    const hex = '0123456789abcdef';
    final target = widget.fingerprint.padRight(16, '0').substring(0, 16);
    final fixed = (t * 16).floor();
    final tick = (_time.value * 60).floor();
    final text = [
      for (var i = 0; i < 16; i++)
        i < fixed ? target[i] : hex[(tick * 7 + i * 5) % 16],
    ].join();
    return [for (var i = 0; i < 16; i += 4) text.substring(i, i + 4)].join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final photos = widget.photos.take(4).toList();
    return Semantics(
      liveRegion: true,
      label: 'Inspection signed',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onDone,
        child: AnimatedBuilder(
          animation: _time,
          builder: (context, _) {
            final gather = _part(0, 0.4);
            final stamp = _part(0.52, 0.72, Motion.snap);
            return Opacity(
              opacity: 1 - _part(0.9, 1),
              child: ColoredBox(
                color: c.bg,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox.square(
                      dimension: 240,
                      child: Stack(
                        alignment: Alignment.center,
                        clipBehavior: Clip.none,
                        children: [
                          for (final (i, path) in photos.indexed)
                            Transform.translate(
                              offset: Offset.fromDirection(
                                math.pi / 4 + i * math.pi / 2,
                                130 * (1 - gather),
                              ),
                              child: Transform.rotate(
                                angle: (i - 1.5) * 0.07 * gather,
                                child: Opacity(
                                  opacity: gather,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      Corners.card,
                                    ),
                                    child: Image.file(
                                      File(path),
                                      width: 140,
                                      height: 172,
                                      fit: BoxFit.cover,
                                      cacheWidth: 420,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          CustomPaint(
                            size: const Size(200, 232),
                            painter: BracketPainter(
                              color: c.good.withValues(alpha: gather),
                              arm: 32,
                              stroke: 4,
                              radius: 14,
                              inset: -18 * (1 - stamp),
                            ),
                          ),
                          if (stamp > 0)
                            Transform.scale(
                              scale: 2 - stamp,
                              child: Opacity(
                                opacity: stamp.clamp(0.0, 1.0),
                                child: CircleAvatar(
                                  radius: 46,
                                  backgroundColor: c.good,
                                  child: Icon(
                                    Icons.verified_outlined,
                                    size: 52,
                                    color: c.bg,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: Gap.xxl),
                    Text(
                      'Signed and sealed',
                      style: context.type.headlineSmall,
                    ),
                    const SizedBox(height: Gap.s),
                    ExcludeSemantics(
                      child: Text(
                        _resolving(_part(0.2, 0.6, Curves.linear)),
                        style: context.type.bodySmall?.copyWith(
                          fontFamily: 'Menlo',
                          fontFamilyFallback: const ['monospace'],
                          fontFeatures: digits,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
