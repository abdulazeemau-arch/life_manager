import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../data/models.dart';
import '../data/repos.dart';
import '../domain/dates.dart';

class _Job {
  _Job(this.title, this.body, this.when, this.match);
  final String title, body;
  final tz.TZDateTime when;
  final DateTimeComponents? match;
}

/// Local reminders scheduled on the device (no server).
class NotificationService {
  NotificationService._();
  static final instance = NotificationService._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  bool get _supported => defaultTargetPlatform != TargetPlatform.windows;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails('reminders', 'Reminders', channelDescription: 'Activity, check-in and bill reminders'),
    iOS: DarwinNotificationDetails(),
  );

  Future<void> init() async {
    if (!_supported) return;
    try {
      tzdata.initializeTimeZones();
      final name = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(name));
    } catch (_) {
      // Falls back to UTC.
    }
    try {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );
      await _plugin.initialize(settings);
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  Future<void> requestPermission() async {
    if (!_supported || !_ready) return;
    try {
      await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
      await _plugin
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    } catch (_) {}
  }

  tz.TZDateTime _nextDaily(int h, int m) {
    final now = tz.TZDateTime.now(tz.local);
    var s = tz.TZDateTime(tz.local, now.year, now.month, now.day, h, m);
    if (!s.isAfter(now)) s = s.add(const Duration(days: 1));
    return s;
  }

  tz.TZDateTime _nextWeekly(int weekday, int h, int m) {
    var s = _nextDaily(h, m);
    while (s.weekday != weekday) {
      s = s.add(const Duration(days: 1));
    }
    return s;
  }

  tz.TZDateTime _nextMonthly(int day, int h, int m) {
    final now = tz.TZDateTime.now(tz.local);
    var s = tz.TZDateTime(tz.local, now.year, now.month, day, h, m);
    if (!s.isAfter(now)) s = tz.TZDateTime(tz.local, now.year, now.month + 1, day, h, m);
    return s;
  }

  tz.TZDateTime _nextYearly(int month, int day, int h, int m) {
    final now = tz.TZDateTime.now(tz.local);
    var s = tz.TZDateTime(tz.local, now.year, month, day, h, m);
    if (!s.isAfter(now)) s = tz.TZDateTime(tz.local, now.year + 1, month, day, h, m);
    return s;
  }

  /// Cancels and re-creates every reminder from current data. Capped at 60 (iOS limit is 64).
  Future<void> rescheduleAll(Repos r) async {
    if (!_supported || !_ready) return;
    try {
      await _plugin.cancelAll();
      final settings = await r.profile.settings();
      if (settings['reminders'] == '0') return;
      final weekStart = int.tryParse(settings['week_start'] ?? '') ?? DateTime.monday;
      final jobs = <_Job>[];

      final ci = parseHm(settings['checkin_time']) ?? (20, 0);
      jobs.add(_Job('Daily check-in', 'How was your day? It takes about 60 seconds.', _nextDaily(ci.$1, ci.$2), DateTimeComponents.time));

      for (final a in await r.activities.activities(activeOnly: true)) {
        final t = parseHm(a.reminderTime);
        switch (a.frequency) {
          case Freq.daily:
            if (t != null) jobs.add(_Job(a.title, 'Time for your daily activity', _nextDaily(t.$1, t.$2), DateTimeComponents.time));
          case Freq.weekly:
            if (t != null) {
              jobs.add(_Job(a.title, 'Weekly activity reminder', _nextWeekly(weekStart, t.$1, t.$2), DateTimeComponents.dayOfWeekAndTime));
            }
          case Freq.monthly:
            {
              final tm = t ?? (9, 0);
              final day = min(a.dueDay ?? 1, 28);
              jobs.add(_Job(a.title, 'Monthly activity due', _nextMonthly(day, tm.$1, tm.$2), DateTimeComponents.dayOfMonthAndTime));
            }
          case Freq.yearly:
            {
              final tm = t ?? (9, 0);
              final month = a.dueMonth ?? 12;
              final day = min(a.dueDay ?? 1, month == 2 ? 28 : 30);
              jobs.add(_Job(a.title, 'Yearly activity due', _nextYearly(month, day, tm.$1, tm.$2), DateTimeComponents.dateAndTime));
            }
        }
      }

      for (final c in await r.contacts.all()) {
        final md = c.birthdayMonthDay;
        if (md == null) continue;
        final day = md.$1 == 2 && md.$2 == 29 ? 28 : md.$2;
        jobs.add(_Job('🎂 ${c.name}\'s birthday', 'Send your wishes today', _nextYearly(md.$1, day, 9, 0), DateTimeComponents.dateAndTime));
      }

      final now = tz.TZDateTime.now(tz.local);
      for (final b in await r.money.recurring(activeOnly: true)) {
        final d = parseYmd(b.nextDue);
        final when = tz.TZDateTime(tz.local, d.year, d.month, d.day, 9);
        if (when.isAfter(now)) jobs.add(_Job('${b.title} due today', 'Tap to record it in Money', when, null));
      }

      var id = 1;
      for (final j in jobs.take(60)) {
        try {
          await _plugin.zonedSchedule(
            id++,
            j.title,
            j.body,
            j.when,
            _details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
            matchDateTimeComponents: j.match,
          );
        } catch (_) {}
      }
    } catch (_) {}
  }
}
