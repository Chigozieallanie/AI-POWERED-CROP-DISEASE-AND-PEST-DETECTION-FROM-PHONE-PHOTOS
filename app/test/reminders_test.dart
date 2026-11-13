import 'package:crop_check/domain/models.dart';
import 'package:crop_check/domain/reminders.dart';
import 'package:flutter_test/flutter_test.dart';

PlantResult _scan(VerdictState state, {Crop crop = Crop.maize}) => PlantResult(
      id: 'r',
      crop: crop,
      state: state,
      findings: state == VerdictState.healthy || state == VerdictState.notSure
          ? const []
          : const [Finding(classId: 'p', certainty: Certainty.likely, leafCount: 2, experimental: false)],
      acceptedLeaves: 3,
      imagePaths: const [],
      modelVersion: 'fake',
      createdAt: DateTime(2026, 11, 14, 15),
    );

void main() {
  final now = DateTime(2026, 11, 14, 15, 30);

  test('every check moves the "check your crops" reminder to 14 days later, at 8 in the morning', () {
    final r = remindersAfterCheck([_scan(VerdictState.healthy)], now, nameOf: (_) => '');
    expect(r, hasLength(1));
    expect(r.single.id, idleReminderId);
    expect(r.single.when, DateTime(2026, 11, 28, 8));
    expect(r.single.title, 'Time to check your crops');
    expect(r.single.route, '/capture');
  });

  test('a problem adds a follow-up for that crop 7 days later', () {
    final scan = _scan(VerdictState.problemFound, crop: Crop.cassava);
    final r = remindersAfterCheck([scan], now, nameOf: (_) => 'Cassava mosaic');
    final follow = r.firstWhere((x) => x.id != idleReminderId);
    expect(follow.id, followUpReminderId(Crop.cassava));
    expect(follow.when, DateTime(2026, 11, 21, 8));
    expect(follow.title, 'Check your cassava again');
    expect(follow.body, 'Last week: Cassava mosaic. Photo the same plants to see if it is getting better.');
    expect(follow.route, '/capture');
  });

  test('weak evidence also gets a follow-up; healthy and not sure do not', () {
    expect(remindersAfterCheck([_scan(VerdictState.weakEvidence)], now, nameOf: (_) => 'x'), hasLength(2));
    expect(remindersAfterCheck([_scan(VerdictState.notSure)], now, nameOf: (_) => 'x'), hasLength(1));
  });

  test('mixed check: one follow-up per sick crop, one idle reminder', () {
    final r = remindersAfterCheck(
      [_scan(VerdictState.problemFound), _scan(VerdictState.problemFound, crop: Crop.cassava)],
      now,
      nameOf: (_) => 'x',
    );
    expect(r.map((x) => x.id).toSet(), {idleReminderId, followUpReminderId(Crop.maize), followUpReminderId(Crop.cassava)});
  });
}
