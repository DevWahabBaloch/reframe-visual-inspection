import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/src/messages.g.dart',
    kotlinOut:
        '../reframe_camera_android/android/src/main/kotlin/dev/reframe/camera/Messages.g.kt',
    kotlinOptions: KotlinOptions(package: 'dev.reframe.camera'),
    swiftOut: '../reframe_camera_ios/ios/Classes/Messages.g.swift',
    dartPackageName: 'reframe_camera_platform_interface',
  ),
)
enum LensDirection { back, front, external }

/// Which native implementation to use. `cameraX` and `camera2` are Android only;
/// `avFoundation` is iOS only. `automatic` works everywhere.
enum CameraBackend { automatic, cameraX, camera2, avFoundation }

enum FlashMode { off, auto, on }

class CameraDescription {
  CameraDescription({
    required this.id,
    required this.lensDirection,
    required this.sensorOrientation,
    required this.focalLengthsMm,
  });
  String id;
  LensDirection lensDirection;
  int sensorOrientation;
  List<double> focalLengthsMm;
}

class CameraConfiguration {
  CameraConfiguration({
    required this.backend,
    required this.lensDirection,
    required this.enableAnalysis,
  });
  CameraBackend backend;
  LensDirection lensDirection;
  bool enableAnalysis;
}

class CameraSession {
  CameraSession({
    required this.textureId,
    required this.previewWidth,
    required this.previewHeight,
    required this.rotationDegrees,
    required this.mirrored,
    required this.activeBackend,
    required this.cameraId,
  });

  int textureId;

  /// Size of the preview buffer, before [rotationDegrees] is applied.
  int previewWidth;
  int previewHeight;

  /// Clockwise rotation Flutter must apply to show the texture upright.
  int rotationDegrees;
  bool mirrored;
  CameraBackend activeBackend;
  String cameraId;
}

/// Only features reported here may be offered to the user.
class CameraCapabilities {
  CameraCapabilities({
    required this.minZoom,
    required this.maxZoom,
    required this.hasFlash,
    required this.hasTorch,
    required this.supportsFocusPoint,
    required this.minExposureOffset,
    required this.maxExposureOffset,
    required this.exposureOffsetStep,
    required this.supportsExposureLock,
    required this.supportsWhiteBalanceLock,
    required this.supportsManualExposure,
    required this.minIso,
    required this.maxIso,
    required this.minExposureDurationNs,
    required this.maxExposureDurationNs,
    required this.supportsManualFocus,
  });
  double minZoom;
  double maxZoom;
  bool hasFlash;
  bool hasTorch;
  bool supportsFocusPoint;
  double minExposureOffset;
  double maxExposureOffset;

  /// 0 means the offset is continuous (AVFoundation).
  double exposureOffsetStep;
  bool supportsExposureLock;
  bool supportsWhiteBalanceLock;
  bool supportsManualExposure;
  int minIso;
  int maxIso;
  int minExposureDurationNs;
  int maxExposureDurationNs;
  bool supportsManualFocus;
}

class CaptureResult {
  CaptureResult({
    required this.path,
    required this.width,
    required this.height,
    required this.capturedAtEpochMs,
    this.iso,
    this.exposureDurationNs,
    this.focalLengthMm,
    this.aperture,
  });
  String path;
  int width;
  int height;
  int capturedAtEpochMs;
  int? iso;
  int? exposureDurationNs;
  double? focalLengthMm;
  double? aperture;
}

enum AlignmentStatus { ok, noReference, tooFewFeatures, notRecognised }

/// How the reference's content appears in the current frame.
class AlignmentReading {
  AlignmentReading({
    required this.status,
    required this.score,
    required this.offsetX,
    required this.offsetY,
    required this.scale,
    required this.rotationDegrees,
    required this.matches,
    required this.inliers,
    required this.processingMicros,
  });
  AlignmentStatus status;

  /// 0..100; meaningful only when [status] is ok.
  double score;

  /// Positive when content sits right of / below its reference position.
  double offsetX;
  double offsetY;

  /// Above 1 the content looks larger than in the reference.
  double scale;

  /// Positive when content is rotated clockwise.
  double rotationDegrees;
  int matches;
  int inliers;
  int processingMicros;
}

enum GrowthStatus { ok, notAligned, noPlant, unreadable }

/// Plant material compared between a reference photo and a newer photo of the
/// same place. Percentages are of the area both photos cover.
class GrowthReading {
  GrowthReading({
    required this.status,
    required this.referenceGreenPercent,
    required this.currentGreenPercent,
    required this.changePercent,
    required this.newPercent,
    required this.lostPercent,
    required this.comparedPercent,
    required this.inliers,
    required this.processingMillis,
    this.changeImagePath,
  });
  GrowthStatus status;
  double referenceGreenPercent;
  double currentGreenPercent;

  /// Change in green area relative to the reference, in percent.
  double changePercent;
  double newPercent;
  double lostPercent;
  double comparedPercent;
  int inliers;
  int processingMillis;

  /// PNG marking new growth (green) and lost material (red), when requested.
  String? changeImagePath;
}

/// Lightweight per-frame measurements. Raw frames never cross into Dart.
class FrameAnalysis {
  FrameAnalysis({
    required this.timestampNs,
    required this.sharpness,
    required this.meanLuma,
    required this.shadowClipped,
    required this.highlightClipped,
    required this.contrast,
    required this.frameDifference,
    this.angularVelocity,
    required this.processingMicros,
    required this.skippedFrames,
    this.alignment,
  });
  int timestampNs;

  /// Variance of the Laplacian on the downsampled luma plane.
  double sharpness;
  double meanLuma;
  double shadowClipped;
  double highlightClipped;
  double contrast;

  /// Mean absolute luma difference from the previous frame (0..255).
  double frameDifference;

  /// Gyroscope magnitude in rad/s; null when there is no gyroscope.
  double? angularVelocity;
  int processingMicros;

  /// Frames received since the last result that were not analysed (rate limit).
  int skippedFrames;

  /// Set only on frames that were compared with the reference.
  AlignmentReading? alignment;
}

@HostApi()
abstract class CameraHostApi {
  @async
  bool requestPermission();

  List<CameraDescription> availableCameras();

  @async
  CameraSession initialize(CameraConfiguration configuration);

  CameraCapabilities capabilities();

  @async
  CaptureResult takePicture();

  @async
  void setZoom(double ratio);

  @async
  void setTorch(bool enabled);

  void setFlashMode(FlashMode mode);

  @async
  void setExposureOffset(double ev);

  /// [x] and [y] are normalised (0..1) in the upright preview.
  @async
  void setFocusPoint(double x, double y);

  @async
  void setExposureLock(bool locked);

  @async
  void setWhiteBalanceLock(bool locked);

  /// Pass nulls to return to auto exposure.
  @async
  void setManualExposure(int? iso, int? durationNs);

  /// Lens position from 0 (infinity) to 1 (closest). Null restores auto focus.
  @async
  void setFocusDistance(double? position);

  /// Loads an upright copy of the photo at [path] as the alignment reference and
  /// returns its feature count. Fails with `reference_unusable`.
  @async
  int setReference(String path);

  void clearReference();

  /// Compares two photos on disk. Needs no camera session. Fails with
  /// `unreadable_photo` when a file cannot be decoded.
  @async
  GrowthReading compareGrowth(
    String referencePath,
    String currentPath,
    String? changeImagePath,
  );

  @async
  void dispose();
}

@FlutterApi()
abstract class CameraFlutterApi {
  void onFrameAnalysis(FrameAnalysis analysis);
  void onCameraError(String code, String message);
}
