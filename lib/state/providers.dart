import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database.dart';
import '../data/models.dart';
import '../data/repos.dart';
import '../domain/badges.dart';
import '../domain/dates.dart';
import '../services/notification_service.dart';

/// Root messenger, so badge toasts survive navigation.
final messengerKey = GlobalKey<ScaffoldMessengerState>();

/// Overridden in main() with the opened database.
final appDbProvider = Provider<AppDatabase>((ref) => throw UnimplementedError('appDbProvider must be overridden'));

final reposProvider = Provider<Repos>((ref) => Repos(ref.watch(appDbProvider)));

/// Bumped after every write; data providers watch it to reload.
final revisionProvider = StateProvider<int>((ref) => 0);

final profileProvider = FutureProvider<Profile?>((ref) async {
  ref.watch(revisionProvider);
  return ref.watch(reposProvider).profile.get();
});

final settingsProvider = FutureProvider<Map<String, String>>((ref) async {
  ref.watch(revisionProvider);
  return ref.watch(reposProvider).profile.settings();
});

final areasProvider = FutureProvider<List<LifeArea>>((ref) async {
  ref.watch(revisionProvider);
  return ref.watch(reposProvider).areas.all();
});

/// All followed activities (including paused ones).
final activitiesProvider = FutureProvider<List<UserActivity>>((ref) async {
  ref.watch(revisionProvider);
  return ref.watch(reposProvider).activities.activities();
});

final currencyProvider = Provider<String>((ref) => ref.watch(profileProvider).valueOrNull?.currency ?? 'USD');

final weekStartProvider = Provider<int>((ref) {
  final s = ref.watch(settingsProvider).valueOrNull?['week_start'];
  return int.tryParse(s ?? '') ?? DateTime.monday;
});

final themeModeProvider = Provider<ThemeMode>((ref) {
  switch (ref.watch(settingsProvider).valueOrNull?['theme']) {
    case 'light':
      return ThemeMode.light;
    case 'dark':
      return ThemeMode.dark;
    default:
      return ThemeMode.system;
  }
});

/// Bottom navigation: 0 Home, 1 Activity, 3 Money, 4 Stats (2 is Quick Add).
final tabIndexProvider = StateProvider<int>((ref) => 0);
final activitySegProvider = StateProvider<String>((ref) => 'activities');
final moneySegProvider = StateProvider<String>((ref) => 'spending');
final statsSegProvider = StateProvider<String>((ref) => 'time');

/// Selected Day / Month / Year period per screen key.
final periodProvider = StateProvider.family<Period, String>(
  (ref, key) => Period(key == 'money' ? PeriodType.month : PeriodType.day, today()),
);

/// Whether the app lock screen is showing.
final lockedProvider = StateProvider<bool>((ref) => false);

/// Call after any write: reloads data, optionally reschedules reminders, and awards badges.
Future<void> afterChange(WidgetRef ref, {bool reschedule = false}) async {
  final rev = ref.read(revisionProvider.notifier);
  final repos = ref.read(reposProvider);
  rev.state++;
  if (reschedule) await NotificationService.instance.rescheduleAll(repos);
  try {
    final newly = await evaluateBadges(repos);
    if (newly.isNotEmpty) {
      rev.state++;
      for (final b in newly) {
        messengerKey.currentState?.showSnackBar(SnackBar(
          content: Text('${b.emoji} Badge earned: ${b.name}'),
          behavior: SnackBarBehavior.floating,
        ));
      }
    }
  } catch (_) {}
}
