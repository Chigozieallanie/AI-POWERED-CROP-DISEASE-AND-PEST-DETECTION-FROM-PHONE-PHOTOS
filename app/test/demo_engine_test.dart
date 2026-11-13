import 'package:crop_check/data/demo_diagnosis.dart';
import 'package:crop_check/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final engine = DemoDiagnosisService();

  test('demo checkPhoto reports a crop', () async {
    final check = await engine.checkPhoto('/photos/maize_1.jpg');
    expect((check.status, check.crop), (PhotoStatus.accepted, Crop.maize));
  });

  test('demo diagnose picks maize when most photos are maize', () async {
    final result = await engine.diagnose(['/p/maize_1.jpg', '/p/cassava_1.jpg', '/p/maize_2.jpg']);
    expect(result.crop, Crop.maize);
    expect(result.cropDetected, isTrue);
    expect(result.setAside, 1);
    expect(result.acceptedLeaves, 2);
  });

  test('demo override uses the given crop and marks cropDetected false', () async {
    final result = await engine.diagnose(['/p/maize_1.jpg', '/p/maize_2.jpg'], crop: Crop.cassava);
    expect((result.crop, result.cropDetected, result.setAside, result.acceptedLeaves), (Crop.cassava, false, 0, 2));
  });
}
