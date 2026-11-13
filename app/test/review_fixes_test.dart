import 'package:crop_check/screens/home_screen.dart';
import 'package:crop_check/screens/settings_screen.dart';
import 'package:crop_check/screens/splash_screen.dart';
import 'package:crop_check/theme.dart';
import 'package:crop_check/widgets/brand.dart';
import 'package:crop_check/widgets/nav_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

Color _spanColour(WidgetTester tester, String word) {
  final rich = tester.widget<RichText>(find.descendant(of: find.byType(BrandWordmark), matching: find.byType(RichText)));
  Color? found;
  rich.text.visitChildren((span) {
    if (span is TextSpan && span.text == word) found = span.style!.color;
    return found == null;
  });
  return found!;
}

void main() {
  testWidgets('dark mode: whole logo name is readable on Home', (tester) async {
    await pumpApp(tester, const HomeScreen(), brightness: Brightness.dark);
    final bg = platCareTheme(Brightness.dark).scaffoldBackgroundColor;
    expect(contrast(_spanColour(tester, 'Plat'), bg), greaterThanOrEqualTo(4.5));
  });

  for (final brightness in Brightness.values) {
    test('$brightness: button text is readable on primary', () {
      final scheme = platCareTheme(brightness).colorScheme;
      expect(contrast(scheme.onPrimary, scheme.primary), greaterThanOrEqualTo(4.5));
    });

    test('$brightness: accent text is readable on the page', () {
      final theme = platCareTheme(brightness);
      expect(contrast(accentText(theme), theme.scaffoldBackgroundColor), greaterThanOrEqualTo(4.5));
      expect(contrast(accentText(theme), theme.colorScheme.surface), greaterThanOrEqualTo(4.5));
    });

    testWidgets('$brightness: organisations title uses the readable accent', (tester) async {
      await pumpApp(tester, const SettingsScreen(), brightness: brightness);
      final title = tester.widget<Text>(find.text('For organisations'));
      expect(title.style!.color, accentText(platCareTheme(brightness)));
    });
  }

  testWidgets('home labels are never cut off at large text on a small phone', (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpApp(tester, const MediaQuery(
      data: MediaQueryData(size: Size(320, 900), textScaler: TextScaler.linear(2)),
      child: HomeScreen(),
    ));
    for (final label in ['Scan now', 'Cassava', 'Maize']) {
      await tester.scrollUntilVisible(find.text(label), 200, scrollable: find.byType(Scrollable).first);
      final paragraph = tester.renderObject<RenderParagraph>(find.text(label));
      expect(paragraph.didExceedMaxLines, isFalse, reason: label);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('every bottom bar tab shows its name', (tester) async {
    await pumpApp(tester, Scaffold(bottomNavigationBar: PlatNavBar(currentIndex: 0, onSelect: (_) {}, onScan: () {})));
    for (final label in ['Home', 'History', 'Library', 'Settings']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
  });

  testWidgets('splash fits at 2x text on a small phone', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpApp(tester, MediaQuery(
      data: const MediaQueryData(size: Size(320, 640), textScaler: TextScaler.linear(2)),
      child: SplashScreen(onDone: () {}),
    ));
    expect(tester.takeException(), isNull);
    await tester.pump(SplashScreen.duration);
  });
}
