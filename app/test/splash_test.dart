import 'package:crop_check/screens/splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('splash shows the brand, scans, then hands over', (tester) async {
    var done = 0;
    await tester.pumpWidget(MaterialApp(home: SplashScreen(onDone: () => done++)));

    expect(find.byKey(SplashScreen.logoKey), findsOneWidget);
    expect(find.text('PlatCare'), findsOneWidget);
    expect(find.text('Check cassava and maize leaves'), findsOneWidget);
    expect(find.text('Works without internet'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1000));
    expect(done, 0);
    await tester.pump(SplashScreen.duration);
    expect(done, 1);
    await tester.pump(const Duration(seconds: 3));
    expect(done, 1, reason: 'hands over once');
  });

  testWidgets('splash content is centred when the screen is wider than the text', (tester) async {
    tester.view.physicalSize = const Size(1600, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: SplashScreen(onDone: () {})));

    final screenCentre = tester.view.physicalSize.width / tester.view.devicePixelRatio / 2;
    for (final finder in [
      find.byKey(SplashScreen.logoKey),
      find.text('PlatCare'),
      find.text('Check cassava and maize leaves'),
      find.text('Works without internet'),
    ]) {
      expect(tester.getCenter(finder).dx, moreOrLessEquals(screenCentre, epsilon: 12), reason: '$finder');
    }
    await tester.pump(SplashScreen.duration);
  });
}
