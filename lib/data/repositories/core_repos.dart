import 'package:sqflite_common/sqlite_api.dart';

import '../../domain/dates.dart';
import '../database.dart';
import '../models.dart';

abstract class _Repo {
  _Repo(this._app);
  final AppDatabase _app;
  Database get db => _app.db;
}

class ProfileRepo extends _Repo {
  ProfileRepo(super.app);

  Future<Profile?> get() async {
    final r = await db.query('profile', where: 'id = 1');
    return r.isEmpty ? null : Profile.fromMap(r.first);
  }

  Future<void> save(Profile p) => db.insert('profile', p.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);

  Future<Map<String, String>> settings() async {
    final rows = await db.query('settings');
    return {for (final r in rows) r['key'] as String: (r['value'] as String?) ?? ''};
  }

  Future<void> setSetting(String key, String value) =>
      db.insert('settings', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);
}

class AreaRepo extends _Repo {
  AreaRepo(super.app);

  Future<List<LifeArea>> all() async =>
      (await db.query('life_areas', orderBy: 'sort_order')).map(LifeArea.fromMap).toList();

  Future<void> setFocus(int id, bool focus) =>
      db.update('life_areas', {'is_focus': focus ? 1 : 0}, where: 'id = ?', whereArgs: [id]);

  Future<void> setFocusKeys(Set<String> keys) async {
    final batch = db.batch();
    batch.update('life_areas', {'is_focus': 0});
    for (final k in keys) {
      batch.update('life_areas', {'is_focus': 1}, where: 'key = ?', whereArgs: [k]);
    }
    await batch.commit(noResult: true);
  }
}

class ActivityRepo extends _Repo {
  ActivityRepo(super.app);

  Future<List<ActivityTemplate>> templates({int? areaId}) async => (await db.query(
        'activity_templates',
        where: areaId == null ? null : 'area_id = ?',
        whereArgs: areaId == null ? null : [areaId],
        orderBy: 'id',
      ))
          .map(ActivityTemplate.fromMap)
          .toList();

  Future<List<UserActivity>> activities({bool activeOnly = false}) async => (await db.query(
        'user_activities',
        where: activeOnly ? 'active = 1' : null,
        orderBy: 'area_id, id',
      ))
          .map(UserActivity.fromMap)
          .toList();

  Future<int> add(UserActivity a) => db.insert('user_activities', a.toMap()..remove('id'));

  Future<void> update(UserActivity a) => db.update('user_activities', a.toMap(), where: 'id = ?', whereArgs: [a.id]);

  Future<void> delete(int id) async {
    await db.delete('activity_logs', where: 'user_activity_id = ?', whereArgs: [id]);
    await db.update('time_entries', {'user_activity_id': null}, where: 'user_activity_id = ?', whereArgs: [id]);
    await db.delete('user_activities', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<ActivityLog>> logsBetween(DateTime from, DateTime to) async => (await db.query(
        'activity_logs',
        where: 'date BETWEEN ? AND ?',
        whereArgs: [ymd(from), ymd(to)],
      ))
          .map(ActivityLog.fromMap)
          .toList();

  Future<List<ActivityLog>> logsFor(int activityId) async =>
      (await db.query('activity_logs', where: 'user_activity_id = ?', whereArgs: [activityId], orderBy: 'date'))
          .map(ActivityLog.fromMap)
          .toList();

  /// Sets (or clears, when [value] is null) the log for [a] on [date].
  /// Duration activities also create a matching time entry.
  Future<void> setLog(UserActivity a, DateTime date, double? value, {String? note}) async {
    final d = ymd(date);
    await db.transaction((txn) async {
      if (value == null) {
        await txn.delete('activity_logs', where: 'user_activity_id = ? AND date = ?', whereArgs: [a.id, d]);
      } else {
        await txn.insert(
          'activity_logs',
          {'user_activity_id': a.id, 'date': d, 'value': value, 'note': note},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      if (a.inputType == InputType.duration) {
        await txn.delete(
          'time_entries',
          where: "user_activity_id = ? AND source = 'activity' AND start_time LIKE ?",
          whereArgs: [a.id, '$d%'],
        );
        if (value != null && value > 0) {
          final now = DateTime.now();
          final isToday = ymd(now) == d;
          final end = isToday ? now : DateTime(date.year, date.month, date.day, 12);
          var start = end.subtract(Duration(minutes: value.round()));
          if (ymd(start) != d) start = DateTime(date.year, date.month, date.day);
          await txn.insert('time_entries', {
            'area_id': a.areaId,
            'user_activity_id': a.id,
            'label': a.title,
            'is_productive': 1,
            'source': TimeSource.activity,
            'start_time': isoDateTime(start),
            'end_time': isoDateTime(end),
            'duration_min': value.round(),
          });
        }
      }
    });
  }

  /// Latest log date per area id.
  Future<Map<int, String>> lastLogDateByArea() async {
    final rows = await db.rawQuery('''
      SELECT ua.area_id AS area_id, MAX(l.date) AS last_date
      FROM activity_logs l JOIN user_activities ua ON ua.id = l.user_activity_id
      GROUP BY ua.area_id''');
    return {for (final r in rows) r['area_id'] as int: r['last_date'] as String};
  }

  Future<int> countLogs({int? areaId}) async {
    final rows = areaId == null
        ? await db.rawQuery('SELECT COUNT(*) AS c FROM activity_logs WHERE value > 0')
        : await db.rawQuery('''
            SELECT COUNT(*) AS c FROM activity_logs l JOIN user_activities ua ON ua.id = l.user_activity_id
            WHERE l.value > 0 AND ua.area_id = ?''', [areaId]);
    return (rows.first['c'] as int?) ?? 0;
  }
}

class CheckInRepo extends _Repo {
  CheckInRepo(super.app);

  Future<CheckIn?> get(DateTime d) async {
    final r = await db.query('check_ins', where: 'date = ?', whereArgs: [ymd(d)]);
    return r.isEmpty ? null : CheckIn.fromMap(r.first);
  }

  Future<void> save(CheckIn c) => db.insert('check_ins', c.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);

  Future<List<CheckIn>> between(DateTime from, DateTime to) async =>
      (await db.query('check_ins', where: 'date BETWEEN ? AND ?', whereArgs: [ymd(from), ymd(to)], orderBy: 'date'))
          .map(CheckIn.fromMap)
          .toList();

  Future<int> count({bool withGratitude = false}) async {
    final rows = await db.rawQuery(withGratitude
        ? "SELECT COUNT(*) AS c FROM check_ins WHERE gratitude IS NOT NULL AND gratitude != ''"
        : 'SELECT COUNT(*) AS c FROM check_ins');
    return (rows.first['c'] as int?) ?? 0;
  }
}

class PriorityRepo extends _Repo {
  PriorityRepo(super.app);

  Future<List<DailyPriority>> forDate(DateTime d) async =>
      (await db.query('daily_priorities', where: 'date = ?', whereArgs: [ymd(d)], orderBy: 'id'))
          .map(DailyPriority.fromMap)
          .toList();

  Future<int> add(DailyPriority p) => db.insert('daily_priorities', p.toMap()..remove('id'));

  Future<void> update(DailyPriority p) => db.update('daily_priorities', p.toMap(), where: 'id = ?', whereArgs: [p.id]);

  Future<void> delete(int id) => db.delete('daily_priorities', where: 'id = ?', whereArgs: [id]);

  /// Replaces all priorities for a date with the given titles (keeps done state by title).
  Future<void> replaceForDate(DateTime d, List<String> titles) async {
    final existing = await forDate(d);
    final doneTitles = {for (final p in existing) if (p.done) p.title};
    await db.delete('daily_priorities', where: 'date = ?', whereArgs: [ymd(d)]);
    for (final t in titles.where((t) => t.trim().isNotEmpty)) {
      await add(DailyPriority(date: ymd(d), title: t.trim(), done: doneTitles.contains(t.trim())));
    }
  }
}

class ReviewRepo extends _Repo {
  ReviewRepo(super.app);

  Future<WeeklyReview?> getReview(DateTime weekStart) async {
    final r = await db.query('weekly_reviews', where: 'week_start = ?', whereArgs: [ymd(weekStart)]);
    return r.isEmpty ? null : WeeklyReview.fromMap(r.first);
  }

  Future<void> saveReview(WeeklyReview r) =>
      db.insert('weekly_reviews', r.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);

  /// Ratings whose week starts within [from, to].
  Future<List<AreaRating>> ratingsBetween(DateTime from, DateTime to) async =>
      (await db.query('area_ratings', where: 'week_start BETWEEN ? AND ?', whereArgs: [ymd(from), ymd(to)]))
          .map(AreaRating.fromMap)
          .toList();

  Future<Map<int, int>> ratingsForWeek(DateTime weekStart) async {
    final rows = await db.query('area_ratings', where: 'week_start = ?', whereArgs: [ymd(weekStart)]);
    return {for (final r in rows) r['area_id'] as int: r['rating'] as int};
  }

  Future<void> saveRatings(DateTime weekStart, Map<int, int> ratings) async {
    final batch = db.batch();
    ratings.forEach((areaId, rating) {
      batch.insert(
        'area_ratings',
        {'area_id': areaId, 'week_start': ymd(weekStart), 'rating': rating},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
    await batch.commit(noResult: true);
  }

  Future<int> countReviews() async {
    final rows = await db.rawQuery('SELECT COUNT(*) AS c FROM weekly_reviews');
    return (rows.first['c'] as int?) ?? 0;
  }
}
