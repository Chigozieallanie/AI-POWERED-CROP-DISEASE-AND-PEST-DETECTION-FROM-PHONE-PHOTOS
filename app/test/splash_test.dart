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
}
