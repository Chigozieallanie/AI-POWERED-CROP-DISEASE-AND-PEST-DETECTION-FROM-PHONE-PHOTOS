import 'dart:async';

import 'package:crop_check/app.dart';
import 'package:crop_check/domain/models.dart';
import 'package:crop_check/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_engine.dart';
import 'test_helpers.dart';

PlantResult _result({int accepted = 3, int setAside = 0, bool detected = true}) => PlantResult(
      id: 'r0',
      crop: Crop.maize,
      state: VerdictState.healthy,
      findings: const [],
      acceptedLeaves: accepted,
      imagePaths: const ['a.jpg', 'b.jpg', 'c.jpg'],
      modelVersion: 'fake',
      createdAt: DateTime(2026, 11, 13),
      setAside: setAside,
      cropDetected: detected,
    );

Future<(ProviderContainer, FakeEngine)> _open(WidgetTester tester, PlantResult result) async {
  final engine = FakeEngine({
    for (final p in result.imagePaths) p: const PhotoCheck(PhotoStatus.accepted, crop: Crop.maize),
  });
  final container = await pumpRouter(tester, location: '/home', engine: engine);
  container.read(scansProvider.notifier).add(result);
  container.read(routerProvider).push('/result/${result.id}');
  await tester.pumpAndSettle();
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
    await tester.pumpAndSettle();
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
    await tester.pumpAndSettle();
    expect(container.read(scansProvider).single.createdAt, DateTime(2026, 11, 13));
  });

  testWidgets('correction is saved even if the farmer leaves the screen', (tester) async {
    final (container, engine) = await _open(tester, _result());
    engine.hold = Completer<void>();
    await tester.tap(find.text('Not maize? Check as cassava'));
    await tester.pump();
    container.read(routerProvider).pop();
    await tester.pumpAndSettle();
    engine.hold!.complete();
    await tester.pumpAndSettle();
    expect(container.read(scansProvider).single.crop, Crop.cassava);
  });

  testWidgets('after a correction the farmer can go back to automatic', (tester) async {
    final (_, engine) = await _open(tester, _result(detected: false));
    await tester.tap(find.text('Find the crop automatically'));
    await tester.pumpAndSettle();
    final (_, crop) = engine.diagnoseCalls.single;
    expect(crop, isNull);
  });
}
