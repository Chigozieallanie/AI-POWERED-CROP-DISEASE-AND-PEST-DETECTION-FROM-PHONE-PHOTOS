import 'dart:convert';
import 'dart:io';

import 'package:crop_check/data/asset_content.dart';
import 'package:crop_check/domain/models.dart';
import 'package:crop_check/widgets/medicine_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

final _content = jsonDecode(File('assets/content/medicine.en.json').readAsStringSync()) as List;

void main() {
  test('every disease and pest has medicine guidance with a source or a referral', () {
    final medicine = parseMedicine(_content);
    final classes = (jsonDecode(File('assets/content/classes.json').readAsStringSync()) as List)
        .cast<Map<String, dynamic>>()
        .where((c) => c['kind'] != 'healthy');
    for (final c in classes) {
      final m = medicine[c['id']];
      expect(m, isNotNull, reason: c['id'] as String);
      expect(m!.sources.isNotEmpty || (m.note ?? '').contains('extension officer'), isTrue, reason: c['id'] as String);
    }
  });

  test('virus diseases say no spray cures them; restricted products are not suggested', () {
    final medicine = parseMedicine(_content);
    for (final id in ['cassava_mosaic', 'cassava_brown_streak', 'maize_streak_virus', 'maize_lethal_necrosis']) {
      expect(medicine[id]!.noCure, isTrue, reason: id);
    }
    // Restricted in Uganda since April 2026 to large commercial farms.
    final restricted = {'mancozeb', 'profenofos', 'chlorpyrifos', 'indoxacarb', 'fipronil', 'thiamethoxam', 'carbendazim'};
    for (final m in medicine.values) {
      for (final c in m.chemical) {
        expect(restricted.contains(c.name.toLowerCase()), isFalse, reason: '${m.classId}: ${c.name}');
      }
    }
  });

  testWidgets('no-cure card says so plainly', (tester) async {
    final m = parseMedicine(_content)['maize_streak_virus']!;
    await pumpApp(tester, Scaffold(body: SingleChildScrollView(child: MedicineCard(medicine: m))));
    expect(find.text('No spray cures this'), findsOneWidget);
    expect(find.byIcon(Icons.block_rounded), findsOneWidget);
  });

  testWidgets('pest card lists natural and dealer options and the sources', (tester) async {
    final m = parseMedicine(_content)['fall_armyworm']!;
    await pumpApp(tester, Scaffold(body: SingleChildScrollView(child: MedicineCard(medicine: m))));
    // Natural first, as Plantix does: organic control before chemical.
    expect(find.text('Natural · try first'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Natural · try first')).dy,
        lessThan(tester.getTopLeft(find.text('Ask the dealer for')).dy));
    expect(find.text('Neem (azadirachtin)'), findsOneWidget);
    expect(find.text('Ask the dealer for'), findsOneWidget);
    expect(find.text('Emamectin benzoate'), findsOneWidget);
    expect(find.textContaining('Sources'), findsOneWidget);
  });

  testWidgets('no guidance: dealer symbols only', (tester) async {
    await pumpApp(tester, const Scaffold(body: MedicineCard(medicine: null)));
    expect(find.text('Approved medicine'), findsOneWidget);
  });

  test('model', () => expect(const Medicine(classId: 'x', noCure: false).natural, isEmpty));
}
