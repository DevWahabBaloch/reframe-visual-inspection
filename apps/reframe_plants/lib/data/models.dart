import 'package:reframe_camera/reframe_camera.dart';

class Plant {
  const Plant({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.referencePhotoId,
  });

  final int id;
  final String name;
  final DateTime createdAt;

  /// The photo every later photo is compared with.
  final int referencePhotoId;
}

/// One photo of a plant, with its measurement when one could be made.
class PlantPhoto {
  const PlantPhoto({
    required this.id,
    required this.plantId,
    required this.path,
    required this.takenAt,
    required this.width,
    required this.height,
    this.status,
    this.changePercent,
    this.newPercent,
    this.lostPercent,
    this.greenPercent,
    this.changeImagePath,
  });

  final int id;
  final int plantId;
  final String path;
  final DateTime takenAt;
  final int width;
  final int height;

  /// Null for the reference and for photos saved without a measurement.
  final GrowthStatus? status;
  final double? changePercent;
  final double? newPercent;
  final double? lostPercent;
  final double? greenPercent;
  final String? changeImagePath;

  bool get measured => status == GrowthStatus.ok && changePercent != null;
}

/// A plant with what the library shows about it.
class PlantSummary {
  const PlantSummary({
    required this.plant,
    required this.photoCount,
    required this.latest,
  });

  final Plant plant;
  final int photoCount;
  final PlantPhoto latest;
}
