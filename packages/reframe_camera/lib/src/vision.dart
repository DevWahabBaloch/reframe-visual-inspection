import 'package:reframe_camera_platform_interface/reframe_camera_platform_interface.dart';

/// Image analysis that needs no live camera.
class ReframeVision {
  ReframeVision({CameraHostApi? hostApi}) : _host = hostApi ?? CameraHostApi();

  final CameraHostApi _host;

  /// Measures how the plant in [currentPath] differs from [referencePath],
  /// taken from the same place. [changeImagePath], if given, receives a PNG
  /// marking new growth and lost material.
  ///
  /// The reading's status says when the photos do not match or show no plant.
  /// Throws a `PlatformException` with code `unreadable_photo` for bad files.
  Future<GrowthReading> compareGrowth({
    required String referencePath,
    required String currentPath,
    String? changeImagePath,
  }) => _host.compareGrowth(referencePath, currentPath, changeImagePath);
}
