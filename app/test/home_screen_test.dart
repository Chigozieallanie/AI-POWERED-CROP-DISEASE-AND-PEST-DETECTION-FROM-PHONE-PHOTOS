import 'package:crop_check/domain/models.dart';
import 'package:crop_check/providers.dart';
import 'package:crop_check/screens/home_screen.dart';
import 'package:crop_check/widgets/photo_tips_sheet.dart';
import 'package:crop_check/widgets/brand.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('home shows brand header and three tools', (tester) async {
    await pumpApp(tester, const HomeScreen());
    expect(find.byType(BrandWordmark), findsOneWidget);
    for (final label in ['Check a plant', 'Library', 'Nearby help']) {
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('home has no upgrade prompts', (tester) async {
    await pumpApp(tester, const HomeScreen());
    expect(find.textContaining(RegExp('upgrade|premium|organisation', caseSensitive: false)), findsNothing);
  });

  testWidgets('Check a plant starts a scan', (tester) async {
    await pumpRouter(tester, location: '/home');
    await tester.tap(find.text('Check a plant'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(PhotoTipsSheet), findsOneWidget);
  });

  testWidgets('recent checks appear when there are scans', (tester) async {
    final container = await pumpApp(tester, const HomeScreen());
    expect(find.text('Recent checks'), findsNothing);
    container.read(scansProvider.notifier).add(PlantResult(
          id: 'scan-1',
          crop: Crop.maize,
          state: VerdictState.healthy,
          findings: const [],
          acceptedLeaves: 3,
          imagePaths: const [],
          modelVersion: '0.3.0',
          createdAt: DateTime(2026, 11, 13),
        ));
    await tester.pump();
    expect(find.text('Recent checks'), findsOneWidget);
  });

  testWidgets('home fits at 1.5x text', (tester) async {
    await pumpApp(
      tester,
      const MediaQuery(data: MediaQueryData(size: Size(392, 850), textScaler: TextScaler.linear(1.5)), child: HomeScreen()),
    );
    expect(tester.takeException(), isNull);
  });
}
