import 'package:crop_check/screens/capture_screen.dart';
import 'package:crop_check/screens/home_screen.dart';
import 'package:crop_check/screens/library_screen.dart';
import 'package:crop_check/screens/photo_guide_screen.dart';
import 'package:crop_check/widgets/nav_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('shows four tabs and a scan button', (tester) async {
    await pumpApp(tester, Scaffold(bottomNavigationBar: PlatNavBar(currentIndex: 0, onSelect: (_) {}, onScan: () {})));
    for (final icon in [Icons.home_rounded, Icons.history_rounded, Icons.menu_book_rounded, Icons.place_rounded]) {
      expect(find.byIcon(icon), findsOneWidget);
    }
    expect(find.byKey(PlatNavBar.scanKey), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('tapping a tab reports its index', (tester) async {
    int? picked;
    await pumpApp(tester, Scaffold(bottomNavigationBar: PlatNavBar(currentIndex: 0, onSelect: (i) => picked = i, onScan: () {})));
    await tester.tap(find.byIcon(Icons.menu_book_rounded));
    expect(picked, 2);
  });

  testWidgets('scan opens the crop chooser and goes to the guide first', (tester) async {
    await pumpRouter(tester, location: '/home');
    await tester.tap(find.byKey(PlatNavBar.scanKey));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(BottomSheet), matching: find.text('Maize')));
    await tester.pumpAndSettle();
    expect(find.byType(PhotoGuideScreen), findsOneWidget);
  });

  testWidgets('scan goes to the camera once the guide is done', (tester) async {
    await pumpRouter(tester, location: '/home', prefs: {'welcome_done': true, 'guide_done': true});
    await tester.tap(find.byKey(PlatNavBar.scanKey));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(BottomSheet), matching: find.text('Cassava')));
    await tester.pumpAndSettle();
    expect(find.byType(CaptureScreen), findsOneWidget);
  });

  testWidgets('back from Library returns to Home', (tester) async {
    await pumpRouter(tester, location: '/home');
    await tester.tap(find.byIcon(Icons.menu_book_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(LibraryScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('fits at 1.5x text and leaves room above the bar', (tester) async {
    await pumpApp(
      tester,
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
        child: Scaffold(bottomNavigationBar: PlatNavBar(currentIndex: 3, onSelect: (_) {}, onScan: () {})),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(PlatNavBar)).height, lessThanOrEqualTo(PlatNavBar.height));
  });
}
