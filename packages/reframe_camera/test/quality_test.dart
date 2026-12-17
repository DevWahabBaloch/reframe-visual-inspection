import 'package:flutter_test/flutter_test.dart';
import 'package:reframe_camera/reframe_camera.dart';

FrameAnalysis frame({
  int ms = 0,
  double sharpness = 200,
  double meanLuma = 120,
  double highlights = 0,
  double difference = 1,
  double? gyro = 0.01,
}) => FrameAnalysis(
  timestampNs: ms * 1000000,
  sharpness: sharpness,
  meanLuma: meanLuma,
  shadowClipped: 0,
  highlightClipped: highlights,
  contrast: 50,
  frameDifference: difference,
  angularVelocity: gyro,
  processingMicros: 1,
  skippedFrames: 0,
);

void main() {
  const limits = QualityThresholds();
  QualityAssessment assess(FrameAnalysis f) => QualityAssessment.of(f, limits);

  test('a steady, sharp, well exposed frame is acceptable', () {
    expect(assess(frame()).isAcceptable, isTrue);
  });

  test('each defect raises its own warning', () {
    expect(assess(frame(sharpness: 5)).warnings, {QualityWarning.blurry});
    expect(assess(frame(meanLuma: 20)).warnings, {QualityWarning.tooDark});
    expect(assess(frame(highlights: .5)).warnings, {QualityWarning.tooBright});
    expect(assess(frame(gyro: 1)).warnings, {QualityWarning.moving});
    expect(assess(frame(difference: 30)).warnings, {QualityWarning.moving});
  });

  test('the first frame cannot be judged steady', () {
    expect(assess(frame(difference: -1)).warnings, {QualityWarning.moving});
  });

  test('works without a gyroscope', () {
    expect(assess(frame(gyro: null)).isAcceptable, isTrue);
  });

  group('AutoCaptureMachine', () {
    late AutoCaptureMachine machine;
    bool feed(int ms, {bool good = true, bool gate = true}) => machine.onFrame(
      assess(frame(sharpness: good ? 200 : 1)),
      Duration(milliseconds: ms),
      gate: gate,
    );

    setUp(() => machine = AutoCaptureMachine()..arm());

    test('fires once after conditions hold', () {
      final fired = [for (var t = 0; t <= 1500; t += 100) feed(t)];
      expect(fired.where((f) => f), hasLength(1));
      expect(fired.indexOf(true), 7);
      expect(machine.phase, AutoCapturePhase.capturing);
    });

    test('does nothing until armed', () {
      machine = AutoCaptureMachine();
      expect([
        for (var t = 0; t <= 1500; t += 100) feed(t),
      ], isNot(contains(true)));
    });

    test('a sustained bad reading restarts the countdown', () {
      for (var t = 0; t <= 500; t += 100) {
        feed(t);
      }
      feed(600, good: false);
      feed(800, good: false);
      expect(machine.phase, AutoCapturePhase.searching);
      expect(machine.progress, 0);
    });

    test('a single glitch is tolerated', () {
      for (var t = 0; t <= 500; t += 100) {
        feed(t);
      }
      feed(600, good: false);
      expect(feed(700), isTrue);
    });

    test('a stall restarts the countdown', () {
      feed(0);
      expect(feed(5000), isFalse);
    });

    test('a closed gate blocks capture', () {
      expect([
        for (var t = 0; t <= 1500; t += 100) feed(t, gate: false),
      ], isNot(contains(true)));
    });

    test('a manual capture leaves a disabled machine disabled', () {
      machine = AutoCaptureMachine()
        ..captureStarted()
        ..captureFinished(success: true);
      expect(machine.phase, AutoCapturePhase.disabled);
    });

    test('completes on success and re-searches on failure', () {
      machine.captureStarted();
      machine.captureFinished(success: false);
      expect(machine.phase, AutoCapturePhase.searching);
      machine.captureStarted();
      machine.captureFinished(success: true);
      expect(machine.phase, AutoCapturePhase.completed);
      expect(feed(9000), isFalse);
    });
  });
}
