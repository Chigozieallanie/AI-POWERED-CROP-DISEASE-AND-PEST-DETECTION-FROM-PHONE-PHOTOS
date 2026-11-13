import 'package:crop_check/data/demo_diagnosis.dart';
import 'dart:ui';

import 'package:crop_check/domain/models.dart';
import 'package:crop_check/domain/spots.dart';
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

  test('diagnose reports each leaf it used', () async {
    final result = await engine.diagnose(['/p/maize_1.jpg', '/p/maize_2.jpg']);
    expect(result.leaves.map((l) => l.path), ['/p/maize_1.jpg', '/p/maize_2.jpg']);
    expect(result.leaves.first.label, 'maize_streak_virus');
    expect(result.leaves.first.spots, isEmpty);
  });

  test('demo locate marks one spot inside the photo', () async {
    final spots = await engine.locate('/p/maize_1.jpg', Crop.maize, 'maize_streak_virus');
    expect(spots, hasLength(1));
    final box = spots.single.box;
    expect(box.left >= 0 && box.top >= 0 && box.right <= 1 && box.bottom <= 1, isTrue);
  });

  test('PlantResult keeps leaves when spots are added', () {
    final r = PlantResult(
      id: 'x', crop: Crop.maize, state: VerdictState.healthy, findings: const [], acceptedLeaves: 1,
      imagePaths: const ['a'], modelVersion: '1', createdAt: DateTime(2026),
      leaves: const [LeafReport(path: 'a', label: 'healthy', score: 0.9)],
    );
    expect(r.leaves.single.spots, isEmpty);
    final updated = r.withLeaves([r.leaves.single.withSpots(const [Spot(Rect.fromLTWH(0, 0, 0.5, 0.5), 1)])]);
    expect(updated.leaves.single.spots, hasLength(1));
    expect((updated.id, updated.crop, updated.createdAt), (r.id, r.crop, r.createdAt));
  });
}
