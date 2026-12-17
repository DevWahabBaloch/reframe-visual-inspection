import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:reframe_camera_platform_interface/reframe_camera_platform_interface.dart';

import 'auto_capture.dart';
import 'guidance.dart';
import 'quality.dart';

class CameraError {
  const CameraError(this.code, this.message);
  final String code;
  final String message;

  @override
  String toString() => 'CameraError($code): $message';
}

/// Drives the native camera. Only one controller can be active at a time.
///
/// Host failures surface as `PlatformException`s with stable codes such as
/// `permission_denied`, `unsupported` and `capture_in_progress`.
class ReframeCameraController extends ChangeNotifier
    implements CameraFlutterApi {
  ReframeCameraController({
    this.backend = CameraBackend.automatic,
    this.lensDirection = LensDirection.back,
    this.enableAnalysis = true,
    this.thresholds = const QualityThresholds(),
    AutoCaptureMachine? autoCapture,
    GuidanceEngine? guidanceEngine,
    CameraHostApi? hostApi,
  }) : autoCapture = autoCapture ?? AutoCaptureMachine(),
       _guidance = guidanceEngine ?? GuidanceEngine(),
       _host = hostApi ?? CameraHostApi();

  final CameraBackend backend;
  final LensDirection lensDirection;
  final bool enableAnalysis;
  final QualityThresholds thresholds;
  final AutoCaptureMachine autoCapture;
  final CameraHostApi _host;
  final GuidanceEngine _guidance;

  /// An "aligned" verdict older than this no longer allows auto capture.
  static const _maxReadingAge = Duration(seconds: 1);

  String? _referencePath;
  AlignmentReading? _alignment;
  Duration? _alignmentTime;

  final _captures = StreamController<CaptureResult>.broadcast();
  final _errors = StreamController<CameraError>.broadcast();

  CameraSession? _session;
  CameraCapabilities? _capabilities;
  FrameAnalysis? _analysis;
  QualityAssessment? _quality;
  Future<void>? _initializing;
  bool _capturing = false;
  bool _disposed = false;

  String? get referencePath => _referencePath;

  /// Latest comparison with the reference; null without one.
  AlignmentReading? get alignment => _alignment;

  /// What to tell the user; null without a reference.
  Guidance? get guidance => _referencePath == null ? null : _guidance.guidance;

  CameraSession? get session => _session;
  CameraCapabilities? get capabilities => _capabilities;
  FrameAnalysis? get analysis => _analysis;
  QualityAssessment? get quality => _quality;
  bool get isInitialized => _session != null;
  bool get isCapturing => _capturing;

  /// Manual and automatic captures.
  Stream<CaptureResult> get captures => _captures.stream;
  Stream<CameraError> get errors => _errors.stream;

  Future<bool> requestPermission() => _host.requestPermission();

  Future<List<CameraDescription>> availableCameras() =>
      _host.availableCameras();

  Future<void> initialize() => _initializing ??= _initialize();

  Future<void> _initialize() async {
    CameraFlutterApi.setUp(this);
    try {
      final session = await _host.initialize(
        CameraConfiguration(
          backend: backend,
          lensDirection: lensDirection,
          enableAnalysis: enableAnalysis,
        ),
      );
      if (_disposed) return;
      final capabilities = await _host.capabilities();
      if (_disposed) return;
      _session = session;
      _capabilities = capabilities;
      notifyListeners();
    } catch (_) {
      _initializing = null; // Allow a retry, e.g. after granting permission.
      rethrow;
    }
  }

  Future<CaptureResult> takePicture() async {
    if (!isInitialized) throw StateError('Camera is not initialized');
    if (_capturing) throw StateError('A capture is already in progress');
    _capturing = true;
    autoCapture.captureStarted();
    notifyListeners();
    var success = false;
    try {
      final result = await _host.takePicture();
      success = true;
      if (!_captures.isClosed) _captures.add(result);
      return result;
    } finally {
      _capturing = false;
      autoCapture.captureFinished(success: success);
      if (!_disposed) notifyListeners();
    }
  }

  /// Guides the user towards the viewpoint of the photo at [path]. While a
  /// reference is set, auto capture also requires alignment.
  ///
  /// Rear camera and portrait only. Fails with `reference_unusable` when the
  /// photo has too little detail.
  Future<void> setReference(String path) async {
    if (!enableAnalysis) throw StateError('Alignment needs enableAnalysis');
    if (lensDirection != LensDirection.back) {
      throw UnsupportedError('Alignment supports the rear camera only');
    }
    _forgetReference();
    await _host.setReference(path);
    if (_disposed) return;
    _referencePath = path;
    notifyListeners();
  }

  Future<void> clearReference() async {
    _forgetReference();
    notifyListeners();
    await _host.clearReference();
  }

  void _forgetReference() {
    _referencePath = null;
    _alignment = null;
    _alignmentTime = null;
    _guidance.reset();
  }

  void setAutoCapture(bool enabled) {
    if (enabled && !enableAnalysis) {
      throw StateError('Auto capture needs enableAnalysis');
    }
    enabled ? autoCapture.arm() : autoCapture.disable();
    notifyListeners();
  }

  Future<void> setZoom(double ratio) => _host.setZoom(ratio);
  Future<void> setTorch(bool enabled) => _host.setTorch(enabled);
  Future<void> setFlashMode(FlashMode mode) => _host.setFlashMode(mode);
  Future<void> setExposureOffset(double ev) => _host.setExposureOffset(ev);
  Future<void> setFocusPoint(double x, double y) =>
      _host.setFocusPoint(x.clamp(0, 1), y.clamp(0, 1));
  Future<void> lockExposure(bool locked) => _host.setExposureLock(locked);
  Future<void> lockWhiteBalance(bool locked) =>
      _host.setWhiteBalanceLock(locked);

  /// Both null returns to auto exposure.
  Future<void> setManualExposure({int? iso, Duration? duration}) {
    if ((iso == null) != (duration == null)) {
      throw ArgumentError('Set both iso and duration, or neither');
    }
    return _host.setManualExposure(
      iso,
      duration == null ? null : duration.inMicroseconds * 1000,
    );
  }

  Future<void> setFocusDistance(double? position) =>
      _host.setFocusDistance(position);

  @override
  void onFrameAnalysis(FrameAnalysis analysis) {
    if (_disposed || !isInitialized) return;
    _analysis = analysis;
    final quality = _quality = QualityAssessment.of(analysis, thresholds);
    final time = Duration(microseconds: analysis.timestampNs ~/ 1000);
    final reading = analysis.alignment;
    if (_referencePath != null && reading != null) {
      _alignment = reading;
      _alignmentTime = time;
      _guidance.add(reading);
    }
    final readingTime = _alignmentTime;
    final fire = autoCapture.onFrame(
      quality,
      time,
      gate:
          _referencePath == null ||
          (_guidance.isAligned &&
              readingTime != null &&
              time - readingTime <= _maxReadingAge),
    );
    notifyListeners();
    if (fire) {
      unawaited(
        takePicture().then<void>(
          (_) {},
          onError: (Object e) {
            if (!_errors.isClosed) {
              _errors.add(CameraError('capture_failed', '$e'));
            }
          },
        ),
      );
    }
  }

  @override
  void onCameraError(String code, String message) {
    if (!_errors.isClosed) _errors.add(CameraError(code, message));
  }

  /// Releases the camera. Safe to call while [initialize] is still running.
  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    autoCapture.disable();
    CameraFlutterApi.setUp(null);
    super.dispose();
    final pending = _initializing;
    _session = null;
    try {
      // Initialise errors were already reported to whoever awaited initialize().
      await pending?.catchError((_) {});
      await _host.dispose();
    } finally {
      await _captures.close();
      await _errors.close();
    }
  }
}
