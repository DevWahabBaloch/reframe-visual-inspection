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

  @async
  void dispose();
}

@FlutterApi()
abstract class CameraFlutterApi {
  void onFrameAnalysis(FrameAnalysis analysis);
  void onCameraError(String code, String message);
}
