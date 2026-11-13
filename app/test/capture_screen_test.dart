import 'package:crop_check/data/leaf_camera.dart';
import 'package:crop_check/screens/capture_screen.dart';
import 'package:crop_check/screens/check_photos_screen.dart';
import 'package:crop_check/widgets/photo_tips_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

class FakeCamera implements LeafCamera {
  FakeCamera({this.available = true});
  final bool available;
  int shots = 0;
  bool torch = false;

  @override
  Future<bool> start() async => available;

  @override
  Widget preview() => const ColoredBox(key: Key('fake-preview'), color: Colors.black);

  @override
  Future<String?> takePicture() async => '/photos/leaf_${++shots}.jpg';

  @override
  Future<void> setTorch(bool on) async => torch = on;

  @override
  Future<void> dispose() async {}
}

Future<FakeCamera> _open(WidgetTester tester, {bool available = true, int tipsShown = 3}) async {
  final camera = FakeCamera(available: available);
  await pumpRouter(
    tester,
    location: '/capture',
    prefs: {'welcome_done': true, 'tips_shown': tipsShown},
    camera: camera,
  );
  return camera;
}

Future<void> _shoot(WidgetTester tester) async {
  await tester.tap(find.byKey(CaptureScreen.shutterKey));
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('live camera with scan frame, shutter, gallery and done', (tester) async {
    await _open(tester);
    expect(find.byKey(const Key('fake-preview')), findsOneWidget);
    expect(find.byKey(CaptureScreen.frameKey), findsOneWidget);
    expect(find.byKey(CaptureScreen.shutterKey), findsOneWidget);
    expect(find.text('Gallery'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(CaptureScreen.doneKey)).onPressed, isNull);
  });

  testWidgets('each shot adds a leaf and moves the counter', (tester) async {
    await _open(tester);
    expect(find.text('Leaf 1 of 6'), findsOneWidget);
    await _shoot(tester);
    expect(find.text('Leaf 2 of 6'), findsOneWidget);
    expect(find.byKey(const Key('thumb-0')), findsOneWidget);
    await tester.tap(find.byKey(const Key('remove-0')));
    await tester.pump();
    expect(find.text('Leaf 1 of 6'), findsOneWidget);
  });

  testWidgets('shutter stops at six leaves', (tester) async {
    final camera = await _open(tester);
    for (var i = 0; i < 7; i++) {
      await _shoot(tester);
    }
    expect(camera.shots, 6);
    expect(find.text('All 6 leaves taken'), findsOneWidget);
  });

  testWidgets('done with three leaves goes to checking', (tester) async {
    await _open(tester);
    for (var i = 0; i < 3; i++) {
      await _shoot(tester);
    }
    await tester.tap(find.byKey(CaptureScreen.doneKey));
    await settle(tester);
    expect(find.byType(CheckPhotosScreen), findsOneWidget);
    await tester.pump(const Duration(seconds: 5)); // Let the demo engine finish its checks.
  });

  testWidgets('no camera: explains and still offers the gallery', (tester) async {
    await _open(tester, available: false);
    expect(find.text('Camera not available'), findsOneWidget);
    expect(find.text('Gallery'), findsOneWidget);
  });

  testWidgets('tips open over the camera for the first scans', (tester) async {
    await _open(tester, tipsShown: 0);
    expect(find.byType(PhotoTipsSheet), findsOneWidget);
  });

  testWidgets('tips stay closed after three scans', (tester) async {
    await _open(tester, tipsShown: 3);
    expect(find.byType(PhotoTipsSheet), findsNothing);
  });

  testWidgets('torch button switches the light', (tester) async {
    final camera = await _open(tester);
    await tester.tap(find.byTooltip('Light'));
    await tester.pump();
    expect(camera.torch, isTrue);
  });
}
