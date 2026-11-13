import 'dart:async';

import 'package:crop_check/domain/models.dart';
import 'package:crop_check/app.dart';
import 'package:crop_check/data/reminder_service.dart';
import 'package:crop_check/providers.dart';
import 'package:crop_check/screens/capture_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_engine.dart';
import 'test_helpers.dart';

void main() {
  testWidgets('accepted photos show their crop', (tester) async {
    final engine = FakeEngine({
      'a.jpg': const PhotoCheck(PhotoStatus.accepted, crop: Crop.maize),
      'b.jpg': const PhotoCheck(PhotoStatus.notLeaf),
    })..hold = Completer<void>();
    final container = await pumpRouter(tester, location: '/home', engine: engine);
    container.read(routerProvider).push('/check', extra: CaptureSession(['a.jpg', 'b.jpg']));
    await tester.pump();
    await tester.pump();
    expect(find.text('Maize leaf'), findsOneWidget);
    expect(find.text(PhotoStatus.notLeaf.message), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300)); // The "finding the crop" step.
    final (paths, crop) = engine.diagnoseCalls.single;
    expect(paths, ['a.jpg']);
    expect(crop, isNull);
    engine.hold!.complete();
    await settle(tester);
  });

  testWidgets('all rejected offers retake', (tester) async {
    final engine = FakeEngine({'b.jpg': const PhotoCheck(PhotoStatus.tooDark)});
    final container = await pumpRouter(tester, location: '/home', engine: engine);
    container.read(routerProvider).push('/check', extra: CaptureSession(['b.jpg']));
    await tester.pumpAndSettle();
    expect(find.text('Retake photos'), findsOneWidget);
    expect(engine.diagnoseCalls, isEmpty);
  });

  testWidgets('shows the steps while it works', (tester) async {
    final engine = FakeEngine({'a.jpg': const PhotoCheck(PhotoStatus.accepted, crop: Crop.maize)})
      ..hold = Completer<void>();
    final container = await pumpRouter(tester, location: '/home', engine: engine);
    container.read(routerProvider).push('/check', extra: CaptureSession(['a.jpg']));
    await tester.pump();
    await tester.pump();
    for (final step in ['Checking photos', 'Finding the crop', 'Looking for problems', 'Marking the spots']) {
      expect(find.text(step), findsOneWidget, reason: step);
    }
    engine.hold!.complete();
    await settle(tester);
  });

  testWidgets('marks spots on leaves with a problem and saves them', (tester) async {
    final engine = FakeEngine({
      'a.jpg': const PhotoCheck(PhotoStatus.accepted, crop: Crop.maize),
      'b.jpg': const PhotoCheck(PhotoStatus.accepted, crop: Crop.maize),
    });
    final container = await pumpRouter(tester, location: '/home', engine: engine);
    container.read(routerProvider).push('/check', extra: CaptureSession(['a.jpg', 'b.jpg']));
    await settle(tester);
    await settle(tester);
    expect(engine.located, ['a.jpg', 'b.jpg']);
    final saved = container.read(scansProvider).single;
    expect(saved.leaves.every((l) => l.spots.isNotEmpty), isTrue);
  });

  testWidgets('mixed crops: each crop is checked and both results are saved', (tester) async {
    final engine = FakeEngine({
      'm1.jpg': const PhotoCheck(PhotoStatus.accepted, crop: Crop.maize),
      'c1.jpg': const PhotoCheck(PhotoStatus.accepted, crop: Crop.cassava),
      'm2.jpg': const PhotoCheck(PhotoStatus.accepted, crop: Crop.maize),
    });
    final container = await pumpRouter(tester, location: '/home', engine: engine);
    container.read(routerProvider).push('/check', extra: CaptureSession(['m1.jpg', 'c1.jpg', 'm2.jpg']));
    await settle(tester);
    await settle(tester);
    final calls = {for (final (paths, crop) in engine.diagnoseCalls) crop: paths};
    expect(calls[Crop.maize], ['m1.jpg', 'm2.jpg']);
    expect(calls[Crop.cassava], ['c1.jpg']);
    final scans = container.read(scansProvider);
    expect(scans.map((s) => s.crop).toSet(), {Crop.maize, Crop.cassava});
    expect(scans.every((s) => s.cropDetected && s.setAside == 0), isTrue);
    expect(scans.map((s) => s.groupId).toSet(), hasLength(1));
    expect(scans.first.groupId, isNotNull);
  });

  testWidgets('a check with a problem sets a follow-up reminder', (tester) async {
    final engine = FakeEngine({'a.jpg': const PhotoCheck(PhotoStatus.accepted, crop: Crop.maize)});
    final container = await pumpRouter(tester, location: '/home', engine: engine);
    container.read(routerProvider).push('/check', extra: CaptureSession(['a.jpg']));
    await settle(tester);
    await settle(tester);
    final reminders = container.read(reminderServiceProvider) as FakeReminders;
    expect(reminders.permissionAsks, 1);
    expect(reminders.scheduled.map((r) => r.title), contains('Check your maize again'));
  });

  testWidgets('reminders switched off: nothing is set', (tester) async {
    final engine = FakeEngine({'a.jpg': const PhotoCheck(PhotoStatus.accepted, crop: Crop.maize)});
    final container = await pumpRouter(tester,
        location: '/home', engine: engine, prefs: {'welcome_done': true, 'reminders_on': false});
    container.read(routerProvider).push('/check', extra: CaptureSession(['a.jpg']));
    await settle(tester);
    await settle(tester);
    final reminders = container.read(reminderServiceProvider) as FakeReminders;
    expect(reminders.scheduled, isEmpty);
    expect(reminders.permissionAsks, 0);
  });
}
