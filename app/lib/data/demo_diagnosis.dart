import '../domain/crop_detection.dart';
import '../domain/models.dart';
import '../domain/verdict.dart';
import 'services.dart';

/// Stand-in engine used when no models are installed. It reads the crop from the
/// file name ("maize" in the path means maize), reports a fixed problem, and the
/// app labels the result as a demo.
class DemoDiagnosisService implements DiagnosisService {
  static const _thresholds = {
    'healthy': 0.7,
    'cassava_mosaic': 0.7,
    'maize_streak_virus': 0.7,
  };

  @override
  bool get isDemo => true;

  Crop _cropOf(String path) => path.toLowerCase().contains('maize') ? Crop.maize : Crop.cassava;

  @override
  Future<PhotoCheck> checkPhoto(String imagePath) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return PhotoCheck(PhotoStatus.accepted, crop: _cropOf(imagePath));
  }

  @override
  Future<PlantResult> diagnose(List<String> imagePaths, {Crop? crop}) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    final crops = [for (final p in imagePaths) _cropOf(p)];
    final chosen = crop ?? pickCrop(crops) ?? Crop.cassava;
    final used = crop == null ? crops.where((c) => c == chosen).length : imagePaths.length;
    final label = chosen == Crop.cassava ? 'cassava_mosaic' : 'maize_streak_virus';
    final verdict = plantVerdict([for (var i = 0; i < used; i++) LeafScore(label, 0.9)], _thresholds);
    final now = DateTime.now();
    return PlantResult(
      id: now.microsecondsSinceEpoch.toString(),
      crop: chosen,
      state: verdict.state,
      findings: [
        for (final f in verdict.findings)
          Finding(classId: f.label, certainty: f.certainty, leafCount: f.leafCount, experimental: f.experimental),
      ],
      acceptedLeaves: verdict.acceptedLeaves,
      imagePaths: List.unmodifiable(imagePaths),
      modelVersion: 'demo',
      createdAt: now,
      setAside: crop == null ? imagePaths.length - used : 0,
      cropDetected: crop == null,
    );
  }
}
