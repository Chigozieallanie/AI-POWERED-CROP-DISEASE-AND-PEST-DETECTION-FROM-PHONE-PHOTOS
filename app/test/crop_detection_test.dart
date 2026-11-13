import 'package:crop_check/domain/crop_detection.dart';
import 'package:crop_check/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('maize leaf above threshold is accepted as maize', () {
    final d = decideLeaf('maize_leaf', 0.9);
    expect((d.status, d.crop), (PhotoStatus.accepted, Crop.maize));
  });

  test('other is not a leaf', () {
    final d = decideLeaf('other', 0.99);
    expect((d.status, d.crop), (PhotoStatus.notLeaf, null));
  });

  test('cassava below 0.6 is not a leaf', () {
    expect(decideLeaf('cassava_leaf', 0.59).status, PhotoStatus.notLeaf);
    expect(decideLeaf('cassava_leaf', 0.6).crop, Crop.cassava);
  });

  test('majority wins', () => expect(pickCrop([Crop.maize, Crop.cassava, Crop.maize]), Crop.maize));

  test('tie goes to first', () => expect(pickCrop([Crop.cassava, Crop.maize]), Crop.cassava));

  test('no leaves gives null', () => expect(pickCrop([]), isNull));

  test('bean leaf among maize does not count', () {
    final decisions = [decideLeaf('maize_leaf', 0.9), decideLeaf('other', 0.9), decideLeaf('maize_leaf', 0.8)];
    final crops = [for (final d in decisions) if (d.crop != null) d.crop!];
    expect(crops, [Crop.maize, Crop.maize]);
    expect(pickCrop(crops), Crop.maize);
  });

  test('PlantResult defaults: setAside 0, cropDetected true', () {
    final r = PlantResult(
      id: 'x', crop: Crop.maize, state: VerdictState.healthy, findings: const [], acceptedLeaves: 3,
      imagePaths: const [], modelVersion: '1', createdAt: DateTime(2026),
    );
    expect((r.setAside, r.cropDetected), (0, true));
    expect(const PhotoCheck(PhotoStatus.accepted, crop: Crop.maize).crop, Crop.maize);
  });

  test('a non-crop leaf is told which crops are supported', () {
    expect(PhotoStatus.notLeaf.message, 'Not a cassava or maize leaf. Retake with one of those.');
  });
}
