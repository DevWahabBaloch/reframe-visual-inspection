class Asset {
  const Asset({
    required this.id,
    required this.name,
    required this.kind,
    required this.notes,
    required this.createdAt,
  });

  final int id;
  final String name;

  /// Free text, for example "Car", "Van" or "Hire equipment".
  final String kind;
  final String notes;
  final DateTime createdAt;
}

/// One standard view of an asset, with the baseline photo that later
/// inspections are compared against.
class Viewpoint {
  const Viewpoint({
    required this.id,
    required this.assetId,
    required this.name,
    required this.position,
    this.photoPath,
    this.sha256,
    this.capturedAt,
  });

  final int id;
  final int assetId;
  final String name;
  final int position;
  final String? photoPath;
  final String? sha256;
  final DateTime? capturedAt;

  bool get hasBaseline => photoPath != null;
}

enum Decision { pending, confirmed, dismissed }

enum FindingSource { suggested, manual }

/// A marked area on an inspection photo. Suggested findings come from the
/// comparison and only count once a person confirms them.
class Finding {
  const Finding({
    required this.id,
    required this.photoId,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.strength,
    required this.source,
    required this.decision,
    required this.note,
    required this.createdAt,
  });

  final int id;
  final int photoId;
  final double x, y, width, height;
  final double strength;
  final FindingSource source;
  final Decision decision;
  final String note;
  final DateTime createdAt;
}

/// How a photo compared with its baseline.
enum Comparison { none, compared, notAligned, failed }

class InspectionPhoto {
  const InspectionPhoto({
    required this.id,
    required this.inspectionId,
    required this.viewpointId,
    required this.viewpointName,
    required this.path,
    required this.sha256,
    required this.baselineSha256,
    required this.takenAt,
    required this.comparison,
    required this.changedPercent,
    required this.overlayPath,
    required this.findings,
  });

  final int id;
  final int inspectionId;
  final int? viewpointId;
  final String viewpointName;
  final String path;
  final String sha256;

  /// Hash of the baseline this photo was compared with, if any.
  final String? baselineSha256;
  final DateTime takenAt;
  final Comparison comparison;
  final double? changedPercent;
  final String? overlayPath;
  final List<Finding> findings;

  int get pending =>
      findings.where((f) => f.decision == Decision.pending).length;
  int get confirmed =>
      findings.where((f) => f.decision == Decision.confirmed).length;
}

enum InspectionStatus { open, complete }

class Inspection {
  const Inspection({
    required this.id,
    required this.assetId,
    required this.label,
    required this.inspector,
    required this.startedAt,
    required this.status,
    required this.notes,
    this.completedAt,
    this.manifestPath,
    this.manifestSha256,
    this.signature,
    this.publicKey,
    this.reportPath,
  });

  final int id;
  final int assetId;
  final String label;
  final String inspector;
  final DateTime startedAt;
  final InspectionStatus status;
  final String notes;
  final DateTime? completedAt;
  final String? manifestPath;
  final String? manifestSha256;
  final String? signature;
  final String? publicKey;
  final String? reportPath;

  bool get isComplete => status == InspectionStatus.complete;
}

class AssetSummary {
  const AssetSummary({
    required this.asset,
    required this.viewpoints,
    required this.baselineCount,
    required this.inspectionCount,
    this.lastInspection,
    this.coverPath,
  });

  final Asset asset;
  final int viewpoints;
  final int baselineCount;
  final int inspectionCount;
  final DateTime? lastInspection;
  final String? coverPath;
}
