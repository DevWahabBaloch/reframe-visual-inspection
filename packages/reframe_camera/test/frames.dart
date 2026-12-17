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

AlignmentReading reading({
  AlignmentStatus status = AlignmentStatus.ok,
  double offsetX = 0,
  double offsetY = 0,
  double scale = 1,
  double rotation = 0,
}) => AlignmentReading(
  status: status,
  score: 0,
  offsetX: offsetX,
  offsetY: offsetY,
  scale: scale,
  rotationDegrees: rotation,
  matches: 100,
  inliers: 90,
  processingMicros: 1,
);
