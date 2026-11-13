import 'spots.dart';

enum Crop {
  cassava('Cassava'),
  maize('Maize');

  const Crop(this.label);
  final String label;
}

enum PhotoStatus {
  accepted('Looks good'),
  tooBlurry('Too blurry. Hold the phone still and retake.'),
  tooDark('Too dark. Retake in daylight.'),
  notLeaf('Not a cassava or maize leaf. Retake with one of those.'),
  wrongCrop('This looks like a different crop.');

  const PhotoStatus(this.message);
  final String message;
}

class PhotoCheck {
  const PhotoCheck(this.status, {this.crop});
  final PhotoStatus status;

  /// The crop the leaf check saw, for accepted photos.
  final Crop? crop;
}

enum VerdictState { problemFound, weakEvidence, healthy, notSure }

enum Certainty {
  weak('Possible, based on few leaves'),
  likely('Likely'),
  veryLikely('Very likely');

  const Certainty(this.label);
  final String label;
}

class Finding {
  const Finding({
    required this.classId,
    required this.certainty,
    required this.leafCount,
    required this.experimental,
  });

  final String classId;
  final Certainty certainty;
  final int leafCount;
  final bool experimental;
}

/// What the crop model said about one leaf photo, and where it saw it.
class LeafReport {
  const LeafReport({required this.path, required this.label, required this.score, this.spots = const []});
  final String path;
  final String label;
  final double score;
  final List<Spot> spots;

  LeafReport withSpots(List<Spot> spots) => LeafReport(path: path, label: label, score: score, spots: spots);
}

class PlantResult {
  const PlantResult({
    required this.id,
    required this.crop,
    required this.state,
    required this.findings,
    required this.acceptedLeaves,
    required this.imagePaths,
    required this.modelVersion,
    required this.createdAt,
    this.setAside = 0,
    this.cropDetected = true,
    this.leaves = const [],
    this.groupId,
  });

  final String id;
  final Crop crop;
  final VerdictState state;
  final List<Finding> findings;
  final int acceptedLeaves;
  final List<String> imagePaths;
  final String modelVersion;
  final DateTime createdAt;

  /// Leaf photos of the other crop, left out of this result.
  final int setAside;

  /// False when the farmer chose the crop with "Check as …".
  final bool cropDetected;

  /// Each leaf photo that was scored, with its spots once located.
  final List<LeafReport> leaves;

  /// Shared by the results of one check that had leaves of more than one crop.
  final String? groupId;

  PlantResult withLeaves(List<LeafReport> leaves) => copy(leaves: leaves);

  PlantResult withGroup(String groupId) => copy(groupId: groupId);

  PlantResult copy({
    String? id,
    List<LeafReport>? leaves,
    String? groupId,
    bool? cropDetected,
    int? setAside,
    DateTime? createdAt,
  }) =>
      PlantResult(
        id: id ?? this.id,
        crop: crop,
        state: state,
        findings: findings,
        acceptedLeaves: acceptedLeaves,
        imagePaths: imagePaths,
        modelVersion: modelVersion,
        createdAt: createdAt ?? this.createdAt,
        setAside: setAside ?? this.setAside,
        cropDetected: cropDetected ?? this.cropDetected,
        leaves: leaves ?? this.leaves,
        groupId: groupId ?? this.groupId,
      );
}

enum ClassKind { disease, pest, healthy }

enum PlaceType {
  dealer('dealer', 'Certified dealer', 'Find a certified dealer'),
  cleanCuttings('clean_cuttings', 'Clean cuttings', 'Find clean cuttings'),
  extensionOffice('extension_office', 'Extension office', 'Find an extension office');

  const PlaceType(this.code, this.label, this.action);
  final String code;
  final String label;
  final String action;

  static PlaceType? fromCode(String? code) {
    for (final type in values) {
      if (type.code == code) return type;
    }
    return null;
  }
}

class ProblemClass {
  const ProblemClass({
    required this.id,
    required this.crop,
    required this.kind,
    required this.name,
    this.technicalName,
    this.referralType,
  });

  final String id;
  final Crop crop;
  final ClassKind kind;
  final String name;
  final String? technicalName;
  final PlaceType? referralType;
}

class Advice {
  const Advice({
    required this.classId,
    required this.stepsNow,
    required this.prevention,
    required this.doNot,
    required this.safety,
    required this.reviewed,
    this.reviewer,
  });

  final String classId;
  final List<String> stepsNow;
  final List<String> prevention;
  final List<String> doNot;
  final List<String> safety;
  final bool reviewed;
  final String? reviewer;
}

class Place {
  const Place({
    required this.id,
    required this.type,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.district,
    required this.certified,
    required this.isSample,
    this.phone,
    this.landmark,
    this.hours,
    this.stocks,
    this.lastChecked,
    this.source,
  });

  final int id;
  final PlaceType type;
  final String name;
  final double latitude;
  final double longitude;
  final String district;
  final bool certified;
  final bool isSample;
  final String? phone;
  final String? landmark;
  final String? hours;
  final String? stocks;
  final String? lastChecked;
  final String? source;
}

class PlaceWithDistance {
  const PlaceWithDistance(this.place, this.distanceKm);
  final Place place;
  final double? distanceKm;
}

/// A product named by its active ingredient, with a short note.
class MedicineItem {
  const MedicineItem({required this.name, this.note = ''});
  final String name;
  final String note;
}

class SourceRef {
  const SourceRef({required this.title, required this.url});
  final String title;
  final String url;
}

/// What to spray (or not) for one problem, from named sources.
class Medicine {
  const Medicine({
    required this.classId,
    required this.noCure,
    this.natural = const [],
    this.chemical = const [],
    this.note,
    this.sources = const [],
  });

  final String classId;

  /// True for problems no spray cures, such as virus diseases.
  final bool noCure;
  final List<String> natural;
  final List<MedicineItem> chemical;
  final String? note;
  final List<SourceRef> sources;
}
