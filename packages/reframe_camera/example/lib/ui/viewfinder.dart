import 'package:flutter/material.dart';
import 'package:reframe_camera/reframe_camera.dart';

import 'theme.dart';

/// What the movement instruction says and shows. Directions are the phone's.
const instructions = <Guidance, (String, IconData)>{
  Guidance.searching: ('Looking for the reference', Icons.search),
  Guidance.improveLighting: ('Add more light', Icons.light_mode_outlined),
  Guidance.notRecognised: ('This is not the reference', Icons.help_outline),
  Guidance.rotateClockwise: ('Rotate right', Icons.rotate_right),
  Guidance.rotateCounterclockwise: ('Rotate left', Icons.rotate_left),
  Guidance.moveCloser: ('Move closer', Icons.zoom_in),
  Guidance.moveFarther: ('Step back', Icons.zoom_out),
  Guidance.moveLeft: ('Move left', Icons.arrow_back),
  Guidance.moveRight: ('Move right', Icons.arrow_forward),
  Guidance.tiltUp: ('Tilt up', Icons.arrow_upward),
  Guidance.tiltDown: ('Tilt down', Icons.arrow_downward),
  Guidance.aligned: ('Aligned', Icons.check),
};

const warningText = <QualityWarning, String>{
  QualityWarning.tooDark: 'Too dark',
  QualityWarning.tooBright: 'Too bright',
  QualityWarning.moving: 'Hold still',
  QualityWarning.blurry: 'Not sharp',
  QualityWarning.lowContrast: 'Little detail',
};

/// The colour that sums up the current state.
Color stateColor(ReframeCameraController camera) => switch (camera.guidance) {
  Guidance.aligned => Palette.good,
  null => Palette.paper,
  _ => Palette.signal,
};

/// Framing marks, the movement instruction and the match meter.
class ViewfinderHud extends StatelessWidget {
  const ViewfinderHud(this.camera, {super.key});

  final ReframeCameraController camera;

  @override
  Widget build(BuildContext context) {
    final guidance = camera.guidance;
    final color = stateColor(camera);
    final alignment = camera.alignment;
    final score = alignment?.status == AlignmentStatus.ok
        ? alignment!.score
        : 0.0;
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(painter: _Marks(color)),
          if (guidance != null) ...[
            Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: Icon(
                  instructions[guidance]!.$2,
                  key: ValueKey(guidance),
                  size: 76,
                  color: color,
                  shadows: const [Shadow(blurRadius: 14)],
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 16,
              child: Semantics(
                liveRegion: true,
                child: _Instruction(
                  text: instructions[guidance]!.$1,
                  color: color,
                  score: score,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Instruction extends StatelessWidget {
  const _Instruction({
    required this.text,
    required this.color,
    required this.score,
  });

  final String text;
  final Color color;
  final double score;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: Palette.ink.withValues(alpha: 0.86),
        borderRadius: BorderRadius.circular(6),
        border: Border(left: BorderSide(color: color, width: 4)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  text,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                score.toStringAsFixed(0),
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w300,
                  fontFeatures: digits,
                  color: color,
                ),
              ),
              const Text(' MATCH', style: labelStyle),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: score / 100,
            minHeight: 3,
            color: color,
            backgroundColor: Palette.line,
          ),
        ],
      ),
    );
  }
}

/// Corner brackets and a centre cross.
class _Marks extends CustomPainter {
  const _Marks(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    const inset = 12.0, arm = 24.0;
    for (final x in [inset, size.width - inset]) {
      for (final y in [inset, size.height - inset]) {
        final dx = x == inset ? arm : -arm;
        final dy = y == inset ? arm : -arm;
        canvas.drawPath(
          Path()
            ..moveTo(x + dx, y)
            ..lineTo(x, y)
            ..lineTo(x, y + dy),
          paint,
        );
      }
    }
    final centre = size.center(Offset.zero);
    paint
      ..strokeWidth = 1
      ..color = color.withValues(alpha: 0.6);
    canvas
      ..drawLine(
        centre - const Offset(9, 0),
        centre + const Offset(9, 0),
        paint,
      )
      ..drawLine(
        centre - const Offset(0, 9),
        centre + const Offset(0, 9),
        paint,
      );
  }

  @override
  bool shouldRepaint(_Marks old) => old.color != color;
}

/// Raw measurements, for developers. Hidden unless switched on.
class Diagnostics extends StatelessWidget {
  const Diagnostics(this.camera, {super.key});

  final ReframeCameraController camera;

  @override
  Widget build(BuildContext context) {
    final a = camera.analysis;
    final session = camera.session;
    if (a == null || session == null) return const SizedBox.shrink();
    final r = camera.alignment;
    String percent(double v) => '${(v * 100).toStringAsFixed(1)}%';
    final lines = [
      '${session.activeBackend.name} '
          '${session.previewWidth}x${session.previewHeight}',
      'sharp ${a.sharpness.toStringAsFixed(0)}  '
          'luma ${a.meanLuma.toStringAsFixed(0)}',
      'gyro ${a.angularVelocity?.toStringAsFixed(2) ?? '-'}  '
          'diff ${a.frameDifference.toStringAsFixed(1)}',
      'frame ${a.processingMicros} µs  auto ${camera.autoCapture.phase.name}',
      if (r != null) ...[
        'align ${r.processingMicros ~/ 1000} ms  inliers ${r.inliers}',
        'x ${percent(r.offsetX)}  y ${percent(r.offsetY)}  '
            'size ${percent(r.scale - 1)}  '
            'rot ${r.rotationDegrees.toStringAsFixed(1)}°',
      ],
    ];
    return Container(
      color: Palette.ink.withValues(alpha: 0.75),
      padding: const EdgeInsets.all(8),
      child: Text(
        lines.join('\n'),
        style: const TextStyle(fontSize: 11, height: 1.4, fontFeatures: digits),
      ),
    );
  }
}
