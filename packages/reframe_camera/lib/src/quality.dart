import 'dart:math' as math;

import 'package:reframe_camera_platform_interface/reframe_camera_platform_interface.dart';

enum QualityWarning { blurry, tooDark, tooBright, lowContrast, moving }

/// Limits for a usable frame.
///
/// The defaults are starting points that have NOT been calibrated on devices.
/// Sharpness in particular depends on the scene and the sensor.
class QualityThresholds {
  const QualityThresholds({
    this.minSharpness = 60,
    this.minMeanLuma = 55,
    this.maxMeanLuma = 205,
    this.maxShadowClipped = 0.35,
    this.maxHighlightClipped = 0.15,
    this.minContrast = 18,
    this.maxAngularVelocity = 0.12,
    this.maxFrameDifference = 6,
  });

  final double minSharpness;
  final double minMeanLuma;
  final double maxMeanLuma;
  final double maxShadowClipped;
  final double maxHighlightClipped;
  final double minContrast;

  /// rad/s from the gyroscope.
  final double maxAngularVelocity;

  /// Mean absolute luma change between analysed frames (0..255).
  final double maxFrameDifference;
}

/// Scores are 0..1, where 0.5 sits exactly on the sharpness or motion limit.
class QualityAssessment {
  const QualityAssessment({
    required this.sharpnessScore,
    required this.motionScore,
    required this.warnings,
  });

  factory QualityAssessment.of(FrameAnalysis frame, QualityThresholds limits) {
    final gyro = frame.angularVelocity;
    final difference = frame.frameDifference;
    // A negative difference means there is no previous frame to compare with.
    final motionRatio = math.max(
      gyro == null ? 0.0 : gyro / limits.maxAngularVelocity,
      difference < 0 ? double.infinity : difference / limits.maxFrameDifference,
    );
    return QualityAssessment(
      sharpnessScore: (frame.sharpness / (2 * limits.minSharpness)).clamp(0, 1),
      motionScore: (1 - motionRatio / 2).clamp(0, 1),
      warnings: {
        if (frame.sharpness < limits.minSharpness) QualityWarning.blurry,
        if (frame.meanLuma < limits.minMeanLuma ||
            frame.shadowClipped > limits.maxShadowClipped)
          QualityWarning.tooDark,
        if (frame.meanLuma > limits.maxMeanLuma ||
            frame.highlightClipped > limits.maxHighlightClipped)
          QualityWarning.tooBright,
        if (frame.contrast < limits.minContrast) QualityWarning.lowContrast,
        if (motionRatio > 1) QualityWarning.moving,
      },
    );
  }

  final double sharpnessScore;
  final double motionScore;
  final Set<QualityWarning> warnings;

  bool get isAcceptable => warnings.isEmpty;
}
