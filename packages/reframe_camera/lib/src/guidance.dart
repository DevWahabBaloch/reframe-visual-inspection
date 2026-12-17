import 'dart:math' as math;

import 'package:reframe_camera_platform_interface/reframe_camera_platform_interface.dart';

/// The single instruction to show. Directions refer to the phone.
enum Guidance {
  searching,
  improveLighting,
  notRecognised,
  rotateClockwise,
  rotateCounterclockwise,
  moveCloser,
  moveFarther,
  moveLeft,
  moveRight,
  tiltUp,
  tiltDown,
  aligned,
}

/// Errors below these count as aligned. Uncalibrated starting values. These are
/// image-space measures, not physical distances.
class AlignmentTolerances {
  const AlignmentTolerances({
    this.offset = 0.03,
    this.logScale = 0.05,
    this.rotationDegrees = 3,
  });

  final double offset;
  final double logScale;
  final double rotationDegrees;
}

enum _Axis { rotation, distance, horizontal, vertical }

/// Turns noisy readings into one steady instruction: readings are smoothed, an
/// instruction is kept until its error is well inside tolerance, and another
/// axis takes over only when it is clearly worse.
class GuidanceEngine {
  GuidanceEngine({
    this.tolerances = const AlignmentTolerances(),
    this.smoothing = 0.5,
    this.release = 0.7,
    this.takeover = 1.5,
  });

  final AlignmentTolerances tolerances;

  /// Weight of the newest reading.
  final double smoothing;

  /// Fraction of the tolerance an error must drop to before moving on.
  final double release;
  final double takeover;

  Map<_Axis, double>? _smoothed;
  _Axis? _current;
  int _misses = 0;
  Guidance _guidance = Guidance.searching;

  Guidance get guidance => _guidance;
  bool get isAligned => _guidance == Guidance.aligned;

  void reset() {
    _smoothed = null;
    _current = null;
    _misses = 0;
    _guidance = Guidance.searching;
  }

  Guidance add(AlignmentReading reading) {
    if (reading.status != AlignmentStatus.ok) {
      // One bad frame must not flash a warning, but it does end "aligned".
      _misses++;
      if (_misses >= 2 || isAligned) {
        _smoothed = null;
        _current = null;
        _guidance = switch (reading.status) {
          AlignmentStatus.tooFewFeatures => Guidance.improveLighting,
          AlignmentStatus.notRecognised => Guidance.notRecognised,
          _ => Guidance.searching,
        };
      }
      return _guidance;
    }
    _misses = 0;

    final raw = {
      _Axis.rotation: reading.rotationDegrees / tolerances.rotationDegrees,
      _Axis.distance: math.log(reading.scale) / tolerances.logScale,
      _Axis.horizontal: reading.offsetX / tolerances.offset,
      _Axis.vertical: reading.offsetY / tolerances.offset,
    };
    final previous = _smoothed;
    final values = _smoothed = {
      for (final entry in raw.entries)
        entry.key: previous == null
            ? entry.value
            : previous[entry.key]! +
                  smoothing * (entry.value - previous[entry.key]!),
    };

    // Rotation first, then distance: both change where the content sits.
    const priority = {
      _Axis.rotation: 1.3,
      _Axis.distance: 1.2,
      _Axis.horizontal: 1.0,
      _Axis.vertical: 1.0,
    };
    double weight(_Axis a) => values[a]!.abs() * priority[a]!;
    final worst = _Axis.values.reduce((a, b) => weight(b) > weight(a) ? b : a);
    final outside = _Axis.values.where((a) => values[a]!.abs() > 1).toList();

    var current = _current;
    if (current != null && values[current]!.abs() <= release) current = null;
    if (current == null) {
      current = outside.isEmpty
          ? null
          : outside.reduce((a, b) => weight(b) > weight(a) ? b : a);
    } else if (values[worst]!.abs() > 1 &&
        weight(worst) > weight(current) * takeover) {
      current = worst;
    }
    _current = current;

    if (current == null) return _guidance = Guidance.aligned;
    final positive = values[current]! > 0;
    return _guidance = switch (current) {
      // Content turned clockwise means the phone turned the other way.
      _Axis.rotation =>
        positive ? Guidance.rotateClockwise : Guidance.rotateCounterclockwise,
      // Content looks bigger: the phone is too close.
      _Axis.distance => positive ? Guidance.moveFarther : Guidance.moveCloser,
      // Content sits to the right: aim further right.
      _Axis.horizontal => positive ? Guidance.moveRight : Guidance.moveLeft,
      // Content sits low: aim further down.
      _Axis.vertical => positive ? Guidance.tiltDown : Guidance.tiltUp,
    };
  }
}
