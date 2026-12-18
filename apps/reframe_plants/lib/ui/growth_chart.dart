import 'package:flutter/material.dart';

import '../data/models.dart';
import 'format.dart';
import 'theme.dart';

/// Change in plant area against the reference, photo by photo.
class GrowthChart extends StatelessWidget {
  const GrowthChart({super.key, required this.photos});

  /// Oldest first. Only measured photos are drawn.
  final List<PlantPhoto> photos;

  @override
  Widget build(BuildContext context) {
    final points = [
      for (final photo in photos)
        if (photo.measured) photo,
    ];
    if (points.isEmpty) {
      return const SizedBox(
        height: 120,
        child: Center(
          child: Text(
            'Take another photo to start the chart.',
            style: TextStyle(color: Palette.muted),
          ),
        ),
      );
    }
    return Semantics(
      label:
          'Growth chart. Latest change ${signed(points.last.changePercent!)} '
          'over ${points.length} measured photos.',
      child: SizedBox(
        height: 160,
        child: CustomPaint(
          size: Size.infinite,
          painter: _ChartPainter(points, photos.first.takenAt),
        ),
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(this.points, this.start);

  final List<PlantPhoto> points;
  final DateTime start;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 36.0, bottom = 22.0, top = 8.0, right = 8.0;
    final plot = Rect.fromLTRB(
      left,
      top,
      size.width - right,
      size.height - bottom,
    );
    final values = [0.0, ...points.map((p) => p.changePercent!)];
    var low = values.reduce((a, b) => a < b ? a : b);
    var high = values.reduce((a, b) => a > b ? a : b);
    if (high - low < 10) {
      high += 5;
      low -= 5;
    }
    final spanDays = points.last.takenAt.difference(start).inHours / 24;
    double x(DateTime t) =>
        plot.left +
        (spanDays <= 0
            ? 0
            : t.difference(start).inHours / 24 / spanDays * plot.width);
    double y(double v) => plot.bottom - (v - low) / (high - low) * plot.height;

    final text = TextPainter(textDirection: TextDirection.ltr);
    void label(String s, Offset at, {bool right = false}) {
      text
        ..text = TextSpan(
          text: s,
          style: const TextStyle(color: Palette.muted, fontSize: 10),
        )
        ..layout();
      text.paint(canvas, right ? at - Offset(text.width, 0) : at);
    }

    final grid = Paint()
      ..color = Palette.line
      ..strokeWidth = 1;
    canvas.drawLine(Offset(plot.left, y(0)), Offset(plot.right, y(0)), grid);
    label('0%', Offset(plot.left - 6, y(0) - 6), right: true);
    label(signed(high), Offset(plot.left - 6, plot.top - 2), right: true);
    label(signed(low), Offset(plot.left - 6, plot.bottom - 10), right: true);
    label(shortDate(start), Offset(plot.left, plot.bottom + 6));
    label(
      shortDate(points.last.takenAt),
      Offset(plot.right, plot.bottom + 6),
      right: true,
    );

    final line = Paint()
      ..color = Palette.signal
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    final path = Path()..moveTo(x(start), y(0));
    for (final p in points) {
      path.lineTo(x(p.takenAt), y(p.changePercent!));
    }
    canvas.drawPath(path, line);
    final dot = Paint()..color = Palette.signal;
    canvas.drawCircle(Offset(x(start), y(0)), 3, dot);
    for (final p in points) {
      canvas.drawCircle(Offset(x(p.takenAt), y(p.changePercent!)), 3, dot);
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.points != points || old.start != start;
}
