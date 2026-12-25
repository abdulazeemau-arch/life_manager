import 'dart:io';

import 'package:health/health.dart';

import '../data/models.dart';
import '../data/repos.dart';
import '../domain/dates.dart';

/// Imports steps and sleep from Health Connect (Android) / HealthKit (iOS) into matching activities.
class HealthService {
  static bool get supported => Platform.isAndroid || Platform.isIOS;

  /// Returns a short result message.
  static Future<String> importLast7Days(Repos r) async {
    if (!supported) return 'Health import is only available on phones.';
    final health = Health();
    await health.configure();
    const types = [HealthDataType.STEPS, HealthDataType.SLEEP_ASLEEP];
    final ok = await health.requestAuthorization(types);
    if (!ok) return 'Health permission was not granted.';

    final acts = await r.activities.activities(activeOnly: true);
    UserActivity? stepsAct;
    UserActivity? sleepAct;
    for (final a in acts) {
      if (stepsAct == null && a.unit == 'steps') stepsAct = a;
      if (sleepAct == null && a.unit == 'h' && a.title.toLowerCase().contains('sleep')) sleepAct = a;
    }
    if (stepsAct == null && sleepAct == null) {
      return 'Follow a "steps" or "sleep" activity first (Physical Health).';
    }

    var imported = 0;
    final t = today();
    for (var i = 0; i < 7; i++) {
      final day = addDays(t, -i);
      final next = addDays(day, 1);
      if (stepsAct != null) {
        final steps = await health.getTotalStepsInInterval(day, i == 0 ? DateTime.now() : next);
        if (steps != null && steps > 0) {
          await r.activities.setLog(stepsAct, day, steps.toDouble());
          imported++;
        }
      }
      if (sleepAct != null) {
        // Sleep that ended on this day's morning: 18:00 the day before -> 12:00.
        final points = await health.getHealthDataFromTypes(
          types: const [HealthDataType.SLEEP_ASLEEP],
          startTime: day.subtract(const Duration(hours: 6)),
          endTime: day.add(const Duration(hours: 12)),
        );
        final minutes = points.fold<int>(0, (s, p) => s + p.dateTo.difference(p.dateFrom).inMinutes);
        if (minutes > 0) {
          await r.activities.setLog(sleepAct, day, (minutes / 60 * 10).round() / 10);
          imported++;
        }
      }
    }
    return imported == 0 ? 'No new health data found.' : 'Imported $imported entries from Health.';
  }
}
