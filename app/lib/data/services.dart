import '../domain/models.dart';
import '../domain/spots.dart';

/// The contract between screens and the engine, from section 6 of the design.
/// Screens only use these, so the real model engine can replace the demo one.
abstract class DiagnosisService {
  /// True while no real models are installed and results are made up.
  bool get isDemo;

  /// Leaf check and quality check for one photo. Accepted photos carry the crop seen.
  Future<PhotoCheck> checkPhoto(String imagePath);

  /// Diagnoses one plant. With [crop] null the crop is picked from the leaves;
  /// with [crop] given (the farmer's correction) that crop's model runs on every leaf photo.
  Future<PlantResult> diagnose(List<String> imagePaths, {Crop? crop});

  /// Where on the photo the [crop] model sees [label]: up to three boxes, strongest first.
  Future<List<Spot>> locate(String imagePath, Crop crop, String label);
}

abstract class ContentRepository {
  /// True while advice is unreviewed or any place is sample data.
  bool get isDemoContent;

  ProblemClass? problemClass(String id);

  List<ProblemClass> library(Crop crop);

  Advice? advice(String classId);

  /// What to spray, or that no spray helps. Null when there is no guidance.
  Medicine? medicine(String classId);

  List<Place> places();

  Place? place(int id);

  List<String> districts();
}
