import 'quality.dart';

enum AutoCapturePhase { disabled, searching, stabilizing, capturing, completed }

/// Decides when to trigger a capture. Pure logic: feed it assessments with
/// monotonic timestamps and it answers "capture now" at most once per arm.
class AutoCaptureMachine {
  AutoCaptureMachine({
    this.stableFor = const Duration(milliseconds: 700),
    this.grace = const Duration(milliseconds: 150),
    this.maxFrameGap = const Duration(milliseconds: 800),
  });

  /// How long conditions must hold before capturing.
  final Duration stableFor;

  /// A bad reading shorter than this does not restart the countdown.
  final Duration grace;

  /// A longer pause in analysis (backgrounding, stall) restarts the countdown.
  final Duration maxFrameGap;

  AutoCapturePhase _phase = AutoCapturePhase.disabled;
  Duration? _goodSince;
  Duration? _badSince;
  Duration? _lastFrame;
  double _progress = 0;

  AutoCapturePhase get phase => _phase;

  /// 0..1 of the stability countdown.
  double get progress => _progress;

  void arm() {
    if (_phase == AutoCapturePhase.capturing) return;
    _reset(AutoCapturePhase.searching);
  }

  void disable() => _reset(AutoCapturePhase.disabled);

  /// Returns true exactly once, when the capture should start.
  ///
  /// [gate] is any extra requirement, such as reference alignment.
  bool onFrame(
    QualityAssessment assessment,
    Duration time, {
    bool gate = true,
  }) {
    if (_phase != AutoCapturePhase.searching &&
        _phase != AutoCapturePhase.stabilizing) {
      return false;
    }
    final last = _lastFrame;
    _lastFrame = time;
    if (last != null && time - last > maxFrameGap) _restart();

    if (assessment.isAcceptable && gate) {
      _badSince = null;
      final since = _goodSince ??= time;
      _phase = AutoCapturePhase.stabilizing;
      _progress = ((time - since).inMicroseconds / stableFor.inMicroseconds)
          .clamp(0, 1);
      if (time - since >= stableFor) {
        _phase = AutoCapturePhase.capturing;
        return true;
      }
    } else {
      final since = _badSince ??= time;
      if (time - since >= grace) _restart();
    }
    return false;
  }

  /// A manual capture also blocks the automatic one. Has no effect while
  /// disabled, so taking a photo never turns automatic capture on.
  void captureStarted() {
    if (_phase != AutoCapturePhase.disabled) {
      _phase = AutoCapturePhase.capturing;
    }
  }

  void captureFinished({required bool success}) {
    if (_phase != AutoCapturePhase.capturing) return;
    _reset(success ? AutoCapturePhase.completed : AutoCapturePhase.searching);
  }

  void _restart() {
    _goodSince = null;
    _badSince = null;
    _progress = 0;
    _phase = AutoCapturePhase.searching;
  }

  void _reset(AutoCapturePhase phase) {
    _restart();
    _lastFrame = null;
    _phase = phase;
  }
}
