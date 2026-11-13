import 'package:crop_check/data/reminder_service.dart';
import 'package:crop_check/providers.dart';
import 'package:crop_check/screens/organisations_screen.dart';
import 'package:crop_check/screens/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('settings shows the organisations card first', (tester) async {
    await pumpApp(tester, const SettingsScreen());
    expect(find.text('For organisations'), findsOneWidget);
    expect(tester.getTopLeft(find.text('For organisations')).dy, lessThan(tester.getTopLeft(find.text('Language')).dy));
  });

  testWidgets('card opens the organisations page', (tester) async {
    await pumpRouter(tester, location: '/settings');
    await tester.tap(find.text('Learn more'));
    await tester.pumpAndSettle();
    expect(find.byType(OrganisationsScreen), findsOneWidget);
    expect(find.textContaining('coming soon'), findsOneWidget);
  });

  testWidgets('photo sharing switch saves the choice', (tester) async {
    final container = await pumpApp(tester, const SettingsScreen());
    expect(container.read(settingsProvider), isFalse);
    await tester.tap(find.byKey(const Key('sharing-switch')));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider), isTrue);
  });

  testWidgets('rows have chevrons', (tester) async {
    await pumpApp(tester, const SettingsScreen());
    expect(find.byIcon(Icons.chevron_right_rounded), findsAtLeastNWidgets(4));
  });

  testWidgets('reminders switch: on by default, off cancels them', (tester) async {
    final container = await pumpApp(tester, const SettingsScreen());
    final row = find.byKey(const Key('reminders-switch'));
    expect(tester.widget<Switch>(row).value, isTrue);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(container.read(remindersOnProvider), isFalse);
    expect((container.read(reminderServiceProvider) as FakeReminders).cancels, 1);
  });
}
