import 'dart:async';

import 'package:crop_check/domain/models.dart';
import 'package:crop_check/app.dart';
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
    final (paths, crop) = engine.diagnoseCalls.single;
    expect(paths, ['a.jpg']);
    expect(crop, isNull);
    engine.hold!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('all rejected offers retake', (tester) async {
    final engine = FakeEngine({'b.jpg': const PhotoCheck(PhotoStatus.tooDark)});
    final container = await pumpRouter(tester, location: '/home', engine: engine);
    container.read(routerProvider).push('/check', extra: CaptureSession(['b.jpg']));
    await tester.pumpAndSettle();
    expect(find.text('Retake photos'), findsOneWidget);
    expect(engine.diagnoseCalls, isEmpty);
  });
}

