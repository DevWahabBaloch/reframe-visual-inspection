import 'package:flutter_test/flutter_test.dart';
import 'package:reframe_camera/reframe_camera.dart';

import 'frames.dart';

void main() {
  late GuidanceEngine engine;
  setUp(() => engine = GuidanceEngine(smoothing: 1));

  test('each error maps to the matching movement', () {
    final cases = {
      reading(offsetX: .1): Guidance.moveRight,
      reading(offsetX: -.1): Guidance.moveLeft,
      reading(offsetY: .1): Guidance.tiltDown,
      reading(offsetY: -.1): Guidance.tiltUp,
      reading(scale: 1.2): Guidance.moveFarther,
      reading(scale: .8): Guidance.moveCloser,
      reading(rotation: 10): Guidance.rotateClockwise,
      reading(rotation: -10): Guidance.rotateCounterclockwise,
      reading(offsetX: .01, rotation: 1): Guidance.aligned,
    };
    for (final MapEntry(:key, :value) in cases.entries) {
      engine.reset();
      expect(engine.add(key), value);
    }
  });

  test('keeps an instruction until the error is well inside tolerance', () {
    engine.add(reading(offsetX: .05));
    expect(engine.add(reading(offsetX: .027)), Guidance.moveRight);
    expect(engine.add(reading(offsetX: .01)), Guidance.aligned);
  });

  test('does not flip between two similar errors', () {
    engine.add(reading(offsetX: .08, offsetY: .07));
    expect(engine.add(reading(offsetX: .07, offsetY: .08)), Guidance.moveRight);
  });

  test('switches when another error becomes clearly worse', () {
    engine.add(reading(offsetX: .06));
    expect(engine.add(reading(offsetX: .06, offsetY: .2)), Guidance.tiltDown);
  });

  test('one bad frame is ignored, two are reported', () {
    final lost = reading(status: AlignmentStatus.notRecognised);
    engine.add(reading(offsetX: .1));
    expect(engine.add(lost), Guidance.moveRight);
    expect(engine.add(lost), Guidance.notRecognised);
  });

  test('a bad frame ends "aligned" at once', () {
    engine.add(reading());
    engine.add(reading(status: AlignmentStatus.tooFewFeatures));
    expect(engine.isAligned, isFalse);
  });

  test('smoothing damps a single outlier', () {
    final smooth = GuidanceEngine(smoothing: .25)..add(reading());
    expect(smooth.add(reading(offsetX: .1)), Guidance.aligned);
  });
}
