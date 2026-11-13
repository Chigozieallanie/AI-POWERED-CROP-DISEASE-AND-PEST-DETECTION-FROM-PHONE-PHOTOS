import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/demo_diagnosis.dart';
import 'data/reminder_service.dart';
import 'data/services.dart';
import 'domain/models.dart';
import 'domain/reminders.dart';

/// Overridden in main() once assets are loaded.
final contentProvider = Provider<ContentRepository>((ref) => throw UnimplementedError());

/// Overridden in main().
final preferencesProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError());

final diagnosisProvider = Provider<DiagnosisService>((ref) => DemoDiagnosisService());

/// The support number. Empty means no agreed number exists, so call buttons stay hidden.
const supportPhone = String.fromEnvironment('SUPPORT_PHONE');

class ScansNotifier extends Notifier<List<PlantResult>> {
  @override
  List<PlantResult> build() => const [];

  void add(PlantResult result) => state = [result, ...state];

  void delete(String id) => state = state.where((s) => s.id != id).toList();

  void deleteAll() => state = const [];

  /// Swaps in a re-run result under the same id, in the same place, keeping the scan time.
  void replace(String id, PlantResult result) => state = [
        for (final scan in state)
          if (scan.id == id) result.copy(id: id, createdAt: scan.createdAt, groupId: scan.groupId) else scan,
      ];

  /// Results from the same check, one per crop, in the order they were saved.
  List<PlantResult> group(String groupId) => [for (final s in state.reversed) if (s.groupId == groupId) s];

  PlantResult? byId(String id) {
    for (final scan in state) {
      if (scan.id == id) return scan;
    }
    return null;
  }
}

final scansProvider = NotifierProvider<ScansNotifier, List<PlantResult>>(ScansNotifier.new);

/// Times the photo tips open by themselves on the camera screen.
const tipsAutoShows = 3;

class SettingsNotifier extends Notifier<bool> {
  static const _welcomeKey = 'welcome_done';
  static const _sharingKey = 'photo_sharing';
  static const _guideKey = 'guide_done';

  SharedPreferences get _prefs => ref.read(preferencesProvider);

  /// State is the photo-sharing choice. Off by default.
  @override
  bool build() => _prefs.getBool(_sharingKey) ?? false;

  bool get welcomeDone => _prefs.getBool(_welcomeKey) ?? false;

  bool get guideDone => _prefs.getBool(_guideKey) ?? false;

  Future<void> finishWelcome({required bool sharePhotos}) async {
    await _prefs.setBool(_welcomeKey, true);
    await setSharing(sharePhotos);
  }

  Future<void> finishGuide() => _prefs.setBool(_guideKey, true);

  static const _tipsKey = 'tips_shown';

  /// How many times the photo tips opened by themselves. They stop after [tipsAutoShows].
  int get tipsShown => _prefs.getInt(_tipsKey) ?? 0;

  Future<void> countTipsShown() => _prefs.setInt(_tipsKey, tipsShown + 1);

  Future<void> setSharing(bool value) async {
    await _prefs.setBool(_sharingKey, value);
    state = value;
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, bool>(SettingsNotifier.new);

/// Whether PlatCare may put reminders on the phone. On by default.
class RemindersOnNotifier extends Notifier<bool> {
  static const _key = 'reminders_on';

  @override
  bool build() => ref.read(preferencesProvider).getBool(_key) ?? true;

  Future<void> set(bool value) async {
    await ref.read(preferencesProvider).setBool(_key, value);
    state = value;
    if (!value) await ref.read(reminderServiceProvider).cancelAll();
  }

  /// Sets the reminders that follow a check. Never fails the check.
  Future<void> afterCheck(List<PlantResult> results, String Function(String) nameOf) async {
    if (!state) return;
    final service = ref.read(reminderServiceProvider);
    try {
      if (!await service.requestPermission()) return;
      for (final r in remindersAfterCheck(results, DateTime.now(), nameOf: nameOf)) {
        await service.schedule(r);
      }
    } catch (_) {
      // A phone that cannot show notifications still gets its result.
    }
  }
}

final remindersOnProvider = NotifierProvider<RemindersOnNotifier, bool>(RemindersOnNotifier.new);
