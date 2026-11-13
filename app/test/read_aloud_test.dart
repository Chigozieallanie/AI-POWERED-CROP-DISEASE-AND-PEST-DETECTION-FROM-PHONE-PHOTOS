import 'package:crop_check/domain/models.dart';
import 'package:crop_check/domain/read_aloud.dart';
import 'package:flutter_test/flutter_test.dart';

PlantResult _scan(VerdictState state, {List<Finding> findings = const []}) => PlantResult(
      id: 'r',
      crop: Crop.maize,
      state: state,
      findings: findings,
      acceptedLeaves: 3,
      imagePaths: const ['a.jpg'],
      modelVersion: 'fake',
      createdAt: DateTime(2026, 11, 14),
    );

const _finding = Finding(classId: 'fall_armyworm', certainty: Certainty.likely, leafCount: 2, experimental: false);
const _advice = Advice(
  classId: 'fall_armyworm',
  stepsNow: ['Check the funnel of each plant.', 'Crush egg masses by hand.'],
  prevention: ['Plant early.'],
  doNot: [],
  safety: [],
  reviewed: false,
);
const _medicine = Medicine(
  classId: 'fall_armyworm',
  noCure: false,
  natural: ['Neem (azadirachtin)'],
  chemical: [MedicineItem(name: 'Emamectin benzoate')],
);

void main() {
  test('problem: name, how sure, steps, natural before medicine', () {
    final lines = resultSummary(_scan(VerdictState.problemFound, findings: [_finding]),
        name: 'Fall armyworm', advice: _advice, medicine: _medicine);
    final all = lines.join(' ');
    expect(lines.first, 'Maize: Fall armyworm. Likely. Seen on 2 of 3 leaves.');
    expect(all, contains('1. Check the funnel of each plant.'));
    expect(all, contains('2. Crush egg masses by hand.'));
    expect(all.indexOf('Neem'), lessThan(all.indexOf('Emamectin')));
    expect(all, contains('Try first: Neem (azadirachtin).'));
    expect(all, contains('Ask the dealer for: Emamectin benzoate.'));
  });

  test('virus: says no spray cures it', () {
    final lines = resultSummary(
      _scan(VerdictState.problemFound, findings: [_finding]),
      name: 'Maize streak',
      advice: null,
      medicine: const Medicine(classId: 'x', noCure: true),
    );
    expect(lines, contains('No spray cures this.'));
  });

  test('healthy and not sure', () {
    expect(resultSummary(_scan(VerdictState.healthy), name: null, advice: null, medicine: null).first,
        'Maize: looks healthy. Based on 3 leaves.');
    expect(resultSummary(_scan(VerdictState.notSure), name: null, advice: null, medicine: null).first,
        'Maize: we are not sure. Retake clear photos in daylight, or ask your extension officer.');
  });

  test('share text ends with the app name', () {
    final text = shareText(['Maize: looks healthy.']);
    expect(text, startsWith('Maize: looks healthy.'));
    expect(text, endsWith('Checked with PlatCare'));
  });
}
