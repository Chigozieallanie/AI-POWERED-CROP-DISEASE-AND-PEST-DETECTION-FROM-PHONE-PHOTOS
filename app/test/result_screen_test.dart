import 'dart:async';

import 'package:crop_check/app.dart';
import 'package:crop_check/data/voice.dart';
import 'package:crop_check/domain/models.dart';
import 'package:crop_check/domain/spots.dart';
import 'package:crop_check/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:crop_check/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_engine.dart';
import 'test_helpers.dart';

PlantResult _result({int accepted = 3, int setAside = 0, bool detected = true, bool problem = false}) => PlantResult(
      id: 'r0',
      crop: Crop.maize,
      state: problem ? VerdictState.problemFound : VerdictState.healthy,
      findings: problem
          ? const [Finding(classId: 'maize_streak_virus', certainty: Certainty.likely, leafCount: 2, experimental: false)]
          : const [],
      acceptedLeaves: accepted,
      imagePaths: const ['a.jpg', 'b.jpg', 'c.jpg'],
      modelVersion: 'fake',
      createdAt: DateTime(2026, 11, 13),
      setAside: setAside,
      cropDetected: detected,
      leaves: problem
          ? const [
              LeafReport(path: 'a.jpg', label: 'maize_streak_virus', score: 0.92, spots: [
                Spot(Rect.fromLTWH(0.1, 0.42, 0.3, 0.1), 1),
                Spot(Rect.fromLTWH(0.6, 0.45, 0.2, 0.1), 0.7),
              ]),
              LeafReport(path: 'b.jpg', label: 'maize_streak_virus', score: 0.81),
              LeafReport(path: 'c.jpg', label: 'healthy', score: 0.9),
            ]
          : const [],
    );

Future<(ProviderContainer, FakeEngine)> _open(WidgetTester tester, PlantResult result, {bool demoContent = false}) async {
  final engine = FakeEngine({
    for (final p in result.imagePaths) p: const PhotoCheck(PhotoStatus.accepted, crop: Crop.maize),
  });
  final container = await pumpRouter(tester, location: '/home', engine: engine, content: FakeContent(demoContent: demoContent));
  container.read(scansProvider.notifier).add(result);
  container.read(routerProvider).push('/result/${result.id}');
  await settle(tester);
  return (container, engine);
}

void main() {
  testWidgets('result names the detected crop', (tester) async {
    await _open(tester, _result());
    expect(find.text('Maize result'), findsOneWidget);
    expect(find.text('Crop found automatically'), findsOneWidget);
  });

  testWidgets('set-aside note appears', (tester) async {
    await _open(tester, _result(setAside: 2));
    expect(find.text('2 photos looked like cassava and were not used.'), findsOneWidget);
  });

  testWidgets('correction re-runs as the other crop and replaces the result', (tester) async {
    final (container, engine) = await _open(tester, _result());
    await tester.tap(find.text('Not maize? Check as cassava'));
    await settle(tester);
    final (_, crop) = engine.diagnoseCalls.single;
    expect(crop, Crop.cassava);
    expect(find.text('Cassava result'), findsOneWidget);
    expect(container.read(scansProvider), hasLength(1));
    expect(container.read(scansProvider).single.id, 'r0');
  });

  testWidgets('no correction button when no photo was a leaf', (tester) async {
    await _open(tester, _result(accepted: 0));
    expect(find.textContaining('Check as'), findsNothing);
  });

  testWidgets('correction keeps the original scan time', (tester) async {
    final (container, _) = await _open(tester, _result());
    await tester.tap(find.text('Not maize? Check as cassava'));
    await settle(tester);
    expect(container.read(scansProvider).single.createdAt, DateTime(2026, 11, 13));
  });

  testWidgets('correction is saved even if the farmer leaves the screen', (tester) async {
    final (container, engine) = await _open(tester, _result());
    engine.hold = Completer<void>();
    await tester.tap(find.text('Not maize? Check as cassava'));
    await tester.pump();
    container.read(routerProvider).pop();
    await settle(tester);
    engine.hold!.complete();
    await settle(tester);
    expect(container.read(scansProvider).single.crop, Crop.cassava);
  });

  testWidgets('after a correction the farmer can go back to automatic', (tester) async {
    final (_, engine) = await _open(tester, _result(detected: false));
    await tester.tap(find.text('Find the crop automatically'));
    await settle(tester);
    final (_, crop) = engine.diagnoseCalls.single;
    expect(crop, isNull);
  });

  testWidgets('photo shows a labelled marker on each spot', (tester) async {
    // Earlier tests may leave a half-loaded copy of the same photo in the cache.
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    await _open(tester, _result(problem: true));
    // Photo files are read for real (and are missing here), outside the fake clock.
    for (var i = 0; i < 20 && find.byKey(const Key('spot-0-0')).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }
    expect(find.byKey(const Key('spot-0-0')), findsOneWidget);
    expect(find.byKey(const Key('spot-0-1')), findsOneWidget);
    expect(find.text('Maize streak'), findsWidgets);
    expect(find.byIcon(Icons.info_outline_rounded), findsOneWidget);
    expect(find.text('Photo 1 of 3'), findsOneWidget);
  });

  testWidgets('result card: name, big confidence, leaf dots', (tester) async {
    await _open(tester, _result(problem: true));
    final card = find.byKey(const Key('diagnosis-card'));
    expect(find.descendant(of: card, matching: find.text('Maize streak')), findsOneWidget);
    // Mean score of the leaves showing it: (0.92 + 0.81) / 2 = 0.865.
    expect(find.descendant(of: card, matching: find.text('87%')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('Likely')), findsOneWidget);
    expect(find.byKey(const Key('leaf-dot-on')), findsNWidgets(2));
    expect(find.byKey(const Key('leaf-dot-off')), findsNWidgets(1));
  });

  testWidgets('treatment, prevention and safety are tabs of step cards', (tester) async {
    await _open(tester, _result(problem: true));
    final scroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('Treatment'), 300, scrollable: scroll);
    expect(find.text('Prevention'), findsOneWidget);
    expect(find.text('Pull out and destroy plants with streaks.'), findsOneWidget);
    expect(find.byKey(const Key('step-1')), findsOneWidget);
    await tester.tap(find.text('Prevention'));
    await settle(tester);
    expect(find.text('Plant tolerant varieties.'), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const Key('medicine-card')), 300, scrollable: scroll);
    expect(find.text('Not yet checked by an agronomist'), findsOneWidget);
  });

  testWidgets('real models: no demo banner on the result', (tester) async {
    await _open(tester, _result(problem: true), demoContent: true);
    expect(find.byType(DemoBanner), findsOneWidget); // Present in the tree...
    expect(find.textContaining('Demo'), findsNothing); // ...but silent unless the demo engine runs.
  });

  testWidgets('help buttons are fixed at the bottom, side by side, without scrolling', (tester) async {
    await _open(tester, _result(problem: true));
    final bar = find.byKey(const Key('result-actions'));
    expect(bar, findsOneWidget);
    final find1 = find.descendant(of: bar, matching: find.text('Find an extension office'));
    final find2 = find.descendant(of: bar, matching: find.text('Full advice'));
    expect(find1, findsOneWidget);
    expect(find2, findsOneWidget);
    expect(tester.getCenter(find1).dy, closeTo(tester.getCenter(find2).dy, 2));
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(tester.getRect(bar).bottom, closeTo(screen.height, 40));
  });

  testWidgets('medicine shown as symbols with short words', (tester) async {
    await _open(tester, _result(problem: true));
    final scroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.byKey(const Key('medicine-card')), 300, scrollable: scroll);
    final card = find.byKey(const Key('medicine-card'));
    for (final icon in [Icons.medication_rounded, Icons.verified_rounded, Icons.menu_book_rounded]) {
      expect(find.descendant(of: card, matching: find.byIcon(icon)), findsOneWidget);
    }
    for (final word in ['Approved medicine', 'Read the label', 'Wear protection']) {
      expect(find.descendant(of: card, matching: find.text(word)), findsOneWidget);
    }
  });

  testWidgets('each step card has a picture', (tester) async {
    await _open(tester, _result(problem: true));
    await tester.scrollUntilVisible(find.byKey(const Key('step-1')), 300, scrollable: find.byType(Scrollable).first);
    expect(find.byIcon(Icons.delete_outline_rounded), findsOneWidget);
  });

  testWidgets('a mixed check shows a crop switch and opens the other crop', (tester) async {
    final maize = _result(problem: true).withGroup('g1');
    final cassava = PlantResult(
      id: 'r1', crop: Crop.cassava, state: VerdictState.healthy, findings: const [], acceptedLeaves: 1,
      imagePaths: const ['c.jpg'], modelVersion: 'fake', createdAt: DateTime(2026, 11, 13), groupId: 'g1',
    );
    final (container, _) = await _open(tester, maize);
    container.read(scansProvider.notifier).add(cassava);
    await settle(tester);
    final switcher = find.byKey(const Key('crop-switch'));
    expect(find.descendant(of: switcher, matching: find.text('Maize · 3 photos')), findsOneWidget);
    expect(find.descendant(of: switcher, matching: find.text('Cassava · 1 photo')), findsOneWidget);
    await tester.tap(find.text('Cassava · 1 photo'));
    await settle(tester);
    expect(find.text('Cassava result'), findsOneWidget);
  });

  testWidgets('Listen reads the result aloud', (tester) async {
    final (container, _) = await _open(tester, _result(problem: true));
    await tester.tap(find.byKey(const Key('listen')));
    await tester.pump();
    final voice = container.read(voiceProvider) as FakeVoice;
    expect(voice.spoken.single, startsWith('Maize: Maize streak. Likely. Seen on 2 of 3 leaves.'));
    expect(voice.spoken.single, contains('Pull out and destroy plants with streaks.'));
  });

  testWidgets('Share sends the result and the first photo', (tester) async {
    final (container, _) = await _open(tester, _result(problem: true));
    await tester.tap(find.byKey(const Key('share-result')));
    await tester.pump();
    final (text, files) = (container.read(sharerProvider) as FakeSharer).shared.single;
    expect(text, startsWith('Maize: Maize streak.'));
    expect(text, endsWith('Checked with PlatCare'));
    expect(files, ['a.jpg']);
  });
}
