import 'package:crop_check/app.dart';
import 'package:crop_check/data/leaf_camera.dart';
import 'package:crop_check/data/reminder_service.dart';
import 'package:crop_check/data/services.dart';
import 'package:crop_check/domain/reminders.dart';
import 'package:crop_check/data/voice.dart';
import 'package:crop_check/domain/models.dart';
import 'package:crop_check/providers.dart';
import 'package:crop_check/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Records what was read aloud instead of speaking.
class FakeVoice implements Voice {
  final spoken = <String>[];
  int stops = 0;
  @override
  Future<void> speak(String text) async => spoken.add(text);
  @override
  Future<void> stop() async => stops++;
}

/// Records what was shared instead of opening the share sheet.
class FakeSharer implements Sharer {
  final shared = <(String, List<String>)>[];
  @override
  Future<void> share(String text, {List<String> files = const []}) async => shared.add((text, files));
}

/// Records reminders instead of putting them on the phone.
class FakeReminders implements ReminderService {
  final scheduled = <Reminder>[];
  int permissionAsks = 0;
  int cancels = 0;
  @override
  Future<bool> requestPermission() async {
    permissionAsks++;
    return true;
  }

  @override
  Future<void> schedule(Reminder reminder) async {
    scheduled.removeWhere((r) => r.id == reminder.id);
    scheduled.add(reminder);
  }

  @override
  Future<void> cancelAll() async {
    cancels++;
    scheduled.clear();
  }

  @override
  String? takeLaunchRoute() => null;

  @override
  Stream<String> get taps => const Stream.empty();
}

/// Offline content with nothing in it. Screens under test should not need any.
class FakeContent implements ContentRepository {
  FakeContent({this.demoContent = false});

  /// Like the shipped content today: advice unreviewed, places are samples.
  final bool demoContent;

  @override
  bool get isDemoContent => demoContent;
  static const streak = ProblemClass(
    id: 'maize_streak_virus',
    crop: Crop.maize,
    kind: ClassKind.disease,
    name: 'Maize streak',
    technicalName: 'Maize streak virus (MSV)',
    referralType: PlaceType.extensionOffice,
  );

  @override
  ProblemClass? problemClass(String id) => id == streak.id ? streak : null;
  @override
  List<ProblemClass> library(Crop crop) => const [];
  @override
  Advice? advice(String classId) => classId == streak.id
      ? const Advice(
          classId: 'maize_streak_virus',
          stepsNow: ['Pull out and destroy plants with streaks.'],
          prevention: ['Plant tolerant varieties.'],
          doNot: [],
          safety: [],
          reviewed: false,
        )
      : null;
  @override
  Medicine? medicine(String classId) => null;

  @override
  List<Place> places() => const [];
  @override
  Place? place(int id) => null;
  @override
  List<String> districts() => const [];
}

Future<List<Override>> _overrides(
  Map<String, Object> prefs, [
  DiagnosisService? engine,
  LeafCamera? camera,
  ContentRepository? content,
]) async {
  SharedPreferences.setMockInitialValues(prefs);
  final preferences = await SharedPreferences.getInstance();
  return [
    preferencesProvider.overrideWithValue(preferences),
    contentProvider.overrideWithValue(content ?? FakeContent()),
    voiceProvider.overrideWithValue(FakeVoice()),
    sharerProvider.overrideWithValue(FakeSharer()),
    reminderServiceProvider.overrideWithValue(FakeReminders()),
    if (engine != null) diagnosisProvider.overrideWithValue(engine),
    if (camera != null) leafCameraProvider.overrideWith((ref) => camera),
  ];
}

/// Pumps one widget with the app's providers and theme.
Future<ProviderContainer> pumpApp(
  WidgetTester tester,
  Widget child, {
  Map<String, Object> prefs = const {},
  Brightness brightness = Brightness.light,
}) async {
  final container = ProviderContainer(overrides: await _overrides(prefs));
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(theme: platCareTheme(brightness), home: child),
  ));
  return container;
}

/// Pumps the whole app with its router, then opens [location].
Future<ProviderContainer> pumpRouter(
  WidgetTester tester, {
  required String location,
  Map<String, Object> prefs = const {'welcome_done': true},
  DiagnosisService? engine,
  LeafCamera? camera,
  ContentRepository? content,
}) async {
  final container = ProviderContainer(overrides: await _overrides(prefs, engine, camera, content));
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const CropCheckApp()));
  container.read(routerProvider).go(location);
  await settle(tester);
  return container;
}

/// WCAG contrast ratio between two colours.
double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

/// Lets routes and sheets finish opening. Unlike pumpAndSettle it also works on
/// screens with looping animations (the camera scan line, the tips pictures).
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
}
