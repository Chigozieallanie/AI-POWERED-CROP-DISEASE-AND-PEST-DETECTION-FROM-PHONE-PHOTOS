import 'package:crop_check/providers.dart';
import 'package:crop_check/screens/capture_screen.dart';
import 'package:crop_check/widgets/nav_bar.dart';
import 'package:crop_check/widgets/photo_tips_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

Future<void> _next(WidgetTester tester) async {
  await tester.tap(find.byKey(PhotoTipsSheet.nextKey));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  testWidgets('Next stays reachable on a small sideways screen', (tester) async {
    tester.view.physicalSize = const Size(800, 380);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpRouter(tester, location: '/home');
    await tester.tap(find.byKey(PlatNavBar.scanKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.ensureVisible(find.byKey(PhotoTipsSheet.nextKey));
    await tester.tap(find.byKey(PhotoTipsSheet.nextKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Use daylight'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('first scan shows the tips as a bottom sheet, not a page', (tester) async {
    await pumpRouter(tester, location: '/home');
    await tester.tap(find.byKey(PlatNavBar.scanKey));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byType(PhotoTipsSheet), findsOneWidget);
    expect(find.text('Get close'), findsOneWidget);
  });

  testWidgets('each tip is a picture pair with a short caption', (tester) async {
    await pumpApp(tester, const Scaffold(body: PhotoTipsSheet(onStart: _noop)));
    for (final caption in ['Get close', 'Use daylight', 'Hold still', 'Up to 6 leaves']) {
      expect(find.text(caption), findsOneWidget, reason: caption);
      final words = caption.split(' ').length;
      expect(words, lessThanOrEqualTo(4));
      if (caption != 'Up to 6 leaves') {
        expect(find.byIcon(Icons.check_rounded), findsOneWidget, reason: caption);
        expect(find.byIcon(Icons.close_rounded), findsOneWidget, reason: caption);
      }
      if (caption != 'Up to 6 leaves') await _next(tester);
    }
  });

  testWidgets('Start opens the camera and remembers the tips were seen', (tester) async {
    final container = await pumpRouter(tester, location: '/home');
    await tester.tap(find.byKey(PlatNavBar.scanKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    for (var i = 0; i < 3; i++) {
      await _next(tester);
    }
    final start = find.descendant(of: find.byType(PhotoTipsSheet), matching: find.text('Start'));
    expect(start, findsOneWidget);
    await tester.tap(start);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PhotoTipsSheet), findsNothing);
    expect(find.byType(CaptureScreen), findsOneWidget);
    expect(container.read(settingsProvider.notifier).guideDone, isTrue);
  });

  testWidgets('tips can be opened again from the camera screen', (tester) async {
    await pumpRouter(tester, location: '/capture', prefs: {'welcome_done': true, 'guide_done': true});
    await tester.tap(find.byTooltip('Photo tips'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(PhotoTipsSheet), findsOneWidget);
  });
}

void _noop() {}
