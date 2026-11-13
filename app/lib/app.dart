import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'data/reminder_service.dart';
import 'domain/models.dart';
import 'providers.dart';
import 'screens/advice_screen.dart';
import 'screens/capture_screen.dart';
import 'screens/check_photos_screen.dart';
import 'screens/history_screen.dart';
import 'screens/home_screen.dart';
import 'screens/library_screen.dart';
import 'screens/nearby_screen.dart';
import 'screens/organisations_screen.dart';
import 'screens/place_screen.dart';
import 'screens/result_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/welcome_screen.dart';
import 'theme.dart';
import 'widgets/nav_bar.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final settings = ref.read(settingsProvider.notifier);
  return GoRouter(
    initialLocation: '/splash',
    redirect: (context, state) {
      final open = {'/splash', '/welcome'};
      return !settings.welcomeDone && !open.contains(state.matchedLocation)
          ? '/welcome'
          : null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, _) =>
            SplashScreen(onDone: () {
              context.go('/home');
              // Opened by tapping a reminder: go where it points, on top of Home.
              if (ref.read(reminderServiceProvider).takeLaunchRoute() case final route?) context.push(route);
            }),
      ),
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => _TabScaffold(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/home', builder: (_, _) => const HomeScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/history',
                builder: (_, _) => const HistoryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/library',
                builder: (_, _) => const LibraryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
            ],
          ),
        ],
      ),
      GoRoute(path: '/capture', builder: (_, _) => const CaptureScreen()),
      GoRoute(
        path: '/check',
        builder: (_, state) =>
            CheckPhotosScreen(session: state.extra! as CaptureSession),
      ),
      GoRoute(
        path: '/result/:id',
        builder: (_, state) =>
            ResultScreen(scanId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/advice/:classId',
        builder: (_, state) =>
            AdviceScreen(classId: state.pathParameters['classId']!),
      ),
      GoRoute(
        path: '/nearby/:type',
        builder: (_, state) => NearbyScreen(
          initialType: PlaceType.fromCode(state.pathParameters['type']),
        ),
      ),
      GoRoute(
        path: '/place/:id',
        builder: (_, state) =>
            PlaceScreen(placeId: int.parse(state.pathParameters['id']!)),
      ),
      GoRoute(path: '/help', builder: (_, _) => const NearbyScreen()),
      GoRoute(path: '/organisations', builder: (_, _) => const OrganisationsScreen()),
    ],
  );
});

class CropCheckApp extends ConsumerStatefulWidget {
  const CropCheckApp({super.key});

  @override
  ConsumerState<CropCheckApp> createState() => _CropCheckAppState();
}

class _CropCheckAppState extends ConsumerState<CropCheckApp> {
  StreamSubscription<String>? _taps;

  @override
  void initState() {
    super.initState();
    // A reminder tapped while the app is open or in the background.
    _taps = ref.read(reminderServiceProvider).taps.listen((route) => ref.read(routerProvider).push(route));
  }

  @override
  void dispose() {
    _taps?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'PlatCare',
      theme: platCareTheme(Brightness.light),
      darkTheme: platCareTheme(Brightness.dark),
      routerConfig: ref.watch(routerProvider),
    );
  }
}

class _TabScaffold extends ConsumerWidget {
  const _TabScaffold({required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopScope(
      // Back on another tab returns to Home instead of closing the app.
      canPop: shell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) shell.goBranch(0);
      },
      child: Scaffold(
        body: shell,
        bottomNavigationBar: PlatNavBar(
          currentIndex: shell.currentIndex,
          onSelect: (index) => shell.goBranch(
            index,
            initialLocation: index == shell.currentIndex,
          ),
          onScan: () => startScan(context, ref),
        ),
      ),
    );
  }
}

/// Opens the camera. The camera screen shows the photo tips by itself for the first scans.
/// The crop is detected from the photos.
void startScan(BuildContext context, WidgetRef ref) => context.push('/capture');
