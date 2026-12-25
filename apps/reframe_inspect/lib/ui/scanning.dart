import 'dart:io';

import 'package:flutter/material.dart';

import 'motion.dart';
import 'theme.dart';
import 'widgets.dart';

/// Shown while a new photo is compared with its baseline: a line sweeps the
/// picture inside the brackets.
class Scanning extends StatefulWidget {
  const Scanning({super.key, required this.path});

  final String path;

  @override
  State<Scanning> createState() => _ScanningState();
}

class _ScanningState extends State<Scanning>
    with SingleTickerProviderStateMixin {
  late final _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduceMotion(context) ? _sweep.stop() : _sweep.repeat(reverse: true);
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ColoredBox(
      color: c.bg,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomPaint(
              foregroundPainter: BracketPainter(
                color: c.attentionFill,
                arm: 32,
                stroke: 4,
                radius: 14,
              ),
              child: Padding(
                padding: const EdgeInsets.all(Gap.m),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(Corners.thumb),
                  child: SizedBox(
                    width: 220,
                    height: 290,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.file(
                          File(widget.path),
                          fit: BoxFit.cover,
                          cacheWidth: 660,
                        ),
                        AnimatedBuilder(
                          animation: _sweep,
                          builder: (context, _) => Align(
                            alignment: Alignment(
                              0,
                              Curves.easeInOut.transform(_sweep.value) * 2 - 1,
                            ),
                            child: Container(height: 3, color: c.attentionFill),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: Gap.xl),
            Semantics(
              liveRegion: true,
              child: Text(
                'Comparing with the baseline',
                style: context.type.titleMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
