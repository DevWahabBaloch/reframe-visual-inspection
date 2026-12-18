import 'package:reframe_camera_platform_interface/reframe_camera_platform_interface.dart';

/// Image analysis that needs no live camera.
class ReframeVision {
  ReframeVision({CameraHostApi? hostApi}) : _host = hostApi ?? CameraHostApi();

  final CameraHostApi _host;

  /// Finds where the photo at [currentPath] differs from [referencePath], a
  /// photo of the same view. [overlayPath], if given, receives a PNG tinted
  /// where they differ.
  ///
  /// The regions are suggestions for a person to review. They are not a
  /// finding of damage. The reading's status says when the photos do not show
  /// the same view. Throws a `PlatformException` with code `unreadable_photo`
  /// for files that cannot be read.
  Future<ChangeReading> compareChange({
    required String referencePath,
    required String currentPath,
    String? overlayPath,
  }) => _host.compareChange(referencePath, currentPath, overlayPath);
}
