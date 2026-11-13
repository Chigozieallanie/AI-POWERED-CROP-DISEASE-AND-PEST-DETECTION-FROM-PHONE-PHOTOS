import 'package:crop_check/domain/models.dart';
import 'package:crop_check/providers.dart';
import 'package:crop_check/screens/home_screen.dart';
import 'package:crop_check/screens/library_screen.dart';
import 'package:crop_check/widgets/brand.dart';
import 'package:crop_check/widgets/photo_tips_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

PlantResult _scan(VerdictState state) => PlantResult(
      id: 'scan-1',
      crop: Crop.maize,
      state: state,
      findings: const [],
      acceptedLeaves: 3,
      imagePaths: const [],
      modelVersion: '0.3.0',
      createdAt: DateTime(2026, 11, 13),
    );

void main() {
  testWidgets('greeting, brand and one big scan card', (tester) async {
    await pumpApp(tester, const HomeScreen());
    expect(find.byType(BrandWordmark), findsOneWidget);
    expect(find.textContaining(RegExp('Good (morning|afternoon|evening)')), findsOneWidget);
    expect(find.byKey(const Key('scan-hero')), findsOneWidget);
    expect(find.text('Scan now'), findsOneWidget);
  });

  testWidgets('your crops: cassava and maize cards with photos', (tester) async {
    await pumpApp(tester, const HomeScreen());
    expect(find.text('Your crops'), findsOneWidget);
    for (final crop in ['Cassava', 'Maize']) {
      expect(find.descendant(of: find.byKey(Key('crop-$crop')), matching: find.byType(Image)), findsOneWidget);
    }
  });

  testWidgets('Scan now starts a scan', (tester) async {
    await pumpRouter(tester, location: '/home');
    await tester.tap(find.text('Scan now'));
    await settle(tester);
    expect(find.byType(PhotoTipsSheet), findsOneWidget);
  });

  testWidgets('a crop card opens the library', (tester) async {
    await pumpRouter(tester, location: '/home');
    await tester.tap(find.byKey(const Key('crop-Maize')));
    await settle(tester);
    expect(find.byType(LibraryScreen), findsOneWidget);
  });

  testWidgets('recent checks show a status tag', (tester) async {
    final container = await pumpApp(tester, const HomeScreen());
    expect(find.text('Recent checks'), findsNothing);
    container.read(scansProvider.notifier).add(_scan(VerdictState.healthy));
    await tester.pump();
    expect(find.text('Recent checks'), findsOneWidget);
    // Below the fold on a small test screen.
    await tester.scrollUntilVisible(find.text('Healthy'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Healthy'), findsOneWidget);
  });

  testWidgets('help card leads to nearby help', (tester) async {
    await pumpApp(tester, const HomeScreen());
    await tester.scrollUntilVisible(find.byKey(const Key('help-card')), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Find help near you'), findsOneWidget);
  });

  testWidgets('home has no upgrade prompts', (tester) async {
    await pumpApp(tester, const HomeScreen());
    expect(find.textContaining(RegExp('upgrade|premium|organisation', caseSensitive: false)), findsNothing);
  });

  testWidgets('home fits at 1.5x text', (tester) async {
    await pumpApp(
      tester,
      const MediaQuery(data: MediaQueryData(size: Size(392, 850), textScaler: TextScaler.linear(1.5)), child: HomeScreen()),
    );
    expect(tester.takeException(), isNull);
  });
}
