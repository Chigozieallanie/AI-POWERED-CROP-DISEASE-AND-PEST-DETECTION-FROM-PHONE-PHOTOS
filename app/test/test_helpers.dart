import 'package:crop_check/app.dart';
import 'package:crop_check/data/leaf_camera.dart';
import 'package:crop_check/data/services.dart';
import 'package:crop_check/domain/models.dart';
import 'package:crop_check/providers.dart';
import 'package:crop_check/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Offline content with nothing in it. Screens under test should not need any.
class FakeContent implements ContentRepository {
  @override
  bool get isDemoContent => false;
  @override
  ProblemClass? problemClass(String id) => null;
  @override
  List<ProblemClass> library(Crop crop) => const [];
  @override
  Advice? advice(String classId) => null;
  @override
  List<Place> places() => const [];
  @override
  Place? place(int id) => null;
  @override
  List<String> districts() => const [];
}

Future<List<Override>> _overrides(Map<String, Object> prefs, [DiagnosisService? engine, LeafCamera? camera]) async {
  SharedPreferences.setMockInitialValues(prefs);
  final preferences = await SharedPreferences.getInstance();
  return [
    preferencesProvider.overrideWithValue(preferences),
    contentProvider.overrideWithValue(FakeContent()),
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
}) async {
  final container = ProviderContainer(overrides: await _overrides(prefs, engine, camera));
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
