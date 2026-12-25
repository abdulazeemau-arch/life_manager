import 'package:sqflite_common/sqlite_api.dart';

import '../../domain/dates.dart';
import '../database.dart';
import '../models.dart';

class TimeRepo {
  TimeRepo(this._app);
  final AppDatabase _app;
  Database get db => _app.db;

  /// Entries that start within [from, toExclusive).
  Future<List<TimeEntry>> entriesBetween(DateTime from, DateTime toExclusive) async => (await db.query(
        'time_entries',
        where: 'start_time >= ? AND start_time < ?',
        whereArgs: [isoDateTime(from), isoDateTime(toExclusive)],
        orderBy: 'start_time',
      ))
          .map(TimeEntry.fromMap)
          .toList();

  /// Entries for the given dates (inclusive).
  Future<List<TimeEntry>> entriesForDays(DateTime fromDay, DateTime toDay) =>
      entriesBetween(dateOnly(fromDay), addDays(dateOnly(toDay), 1));

  Future<TimeEntry?> running() async {
    final r = await db.query('time_entries', where: 'end_time IS NULL', orderBy: 'start_time DESC', limit: 1);
    return r.isEmpty ? null : TimeEntry.fromMap(r.first);
  }

  /// Starts a timer (stops any running one first).
  Future<void> start({int? areaId, String? label, bool productive = true}) async {
    final r = await running();
    if (r != null) await stop(r);
    await db.insert('time_entries', {
      'area_id': areaId,
      'label': label,
      'is_productive': productive ? 1 : 0,
      'source': TimeSource.timer,
      'start_time': isoDateTime(DateTime.now()),
    });
  }

  Future<void> stop(TimeEntry e) async {
    final end = DateTime.now();
    await db.update(
      'time_entries',
      {'end_time': isoDateTime(end), 'duration_min': end.difference(e.start).inMinutes},
      where: 'id = ?',
      whereArgs: [e.id],
    );
  }

  Future<int> add(TimeEntry e) {
    final m = e.toMap()..remove('id');
    if (e.end != null && e.durationMin == null) m['duration_min'] = e.end!.difference(e.start).inMinutes;
    return db.insert('time_entries', m);
  }

  Future<void> delete(int id) => db.delete('time_entries', where: 'id = ?', whereArgs: [id]);
}
