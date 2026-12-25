import 'package:sqflite_common/sqlite_api.dart';

import '../../domain/dates.dart';
import '../database.dart';
import '../models.dart';

abstract class _Repo {
  _Repo(this._app);
  final AppDatabase _app;
  Database get db => _app.db;
}

class GoalRepo extends _Repo {
  GoalRepo(super.app);

  Future<List<Goal>> all() async =>
      (await db.query('goals', orderBy: "CASE status WHEN 'active' THEN 0 WHEN 'done' THEN 1 ELSE 2 END, deadline IS NULL, deadline, id"))
          .map(Goal.fromMap)
          .toList();

  Future<int> save(Goal g) async {
    if (g.id == null) return db.insert('goals', g.toMap());
    await db.update('goals', g.toMap(), where: 'id = ?', whereArgs: [g.id]);
    return g.id!;
  }

  Future<void> delete(int id) => db.delete('goals', where: 'id = ?', whereArgs: [id]);

  Future<List<Milestone>> milestones(int goalId) async =>
      (await db.query('milestones', where: 'goal_id = ?', whereArgs: [goalId], orderBy: 'sort_order, id'))
          .map(Milestone.fromMap)
          .toList();

  Future<Map<int, List<Milestone>>> allMilestones() async {
    final rows = (await db.query('milestones', orderBy: 'sort_order, id')).map(Milestone.fromMap);
    final out = <int, List<Milestone>>{};
    for (final m in rows) {
      out.putIfAbsent(m.goalId, () => []).add(m);
    }
    return out;
  }

  Future<void> addMilestone(int goalId, String title) async {
    final rows = await db.rawQuery('SELECT COALESCE(MAX(sort_order), -1) + 1 AS n FROM milestones WHERE goal_id = ?', [goalId]);
    await db.insert('milestones', {'goal_id': goalId, 'title': title, 'done': 0, 'sort_order': rows.first['n'] as int});
  }

  Future<void> setMilestoneDone(int id, bool done) =>
      db.update('milestones', {'done': done ? 1 : 0}, where: 'id = ?', whereArgs: [id]);

  Future<void> deleteMilestone(int id) => db.delete('milestones', where: 'id = ?', whereArgs: [id]);

  Future<int> countDone() async {
    final rows = await db.rawQuery("SELECT COUNT(*) AS c FROM goals WHERE status = 'done'");
    return (rows.first['c'] as int?) ?? 0;
  }
}

class JournalRepo extends _Repo {
  JournalRepo(super.app);

  Future<List<JournalEntry>> list({int? areaId, int limit = 200}) async {
    final rows = areaId == null
        ? await db.query('journal_entries', orderBy: 'date DESC, id DESC', limit: limit)
        : await db.rawQuery('''
            SELECT e.* FROM journal_entries e JOIN journal_entry_areas a ON a.entry_id = e.id
            WHERE a.area_id = ? ORDER BY e.date DESC, e.id DESC LIMIT ?''', [areaId, limit]);
    if (rows.isEmpty) return [];
    final ids = rows.map((r) => r['id'] as int).toList();
    final tags = await db.query('journal_entry_areas', where: 'entry_id IN (${List.filled(ids.length, '?').join(',')})', whereArgs: ids);
    final byEntry = <int, List<int>>{};
    for (final t in tags) {
      byEntry.putIfAbsent(t['entry_id'] as int, () => []).add(t['area_id'] as int);
    }
    return rows.map((r) => JournalEntry.fromMap(r, byEntry[r['id'] as int] ?? const [])).toList();
  }

  Future<void> save(JournalEntry e) async {
    await db.transaction((txn) async {
      int id;
      if (e.id == null) {
        id = await txn.insert('journal_entries', e.toMap());
      } else {
        id = e.id!;
        await txn.update('journal_entries', e.toMap(), where: 'id = ?', whereArgs: [id]);
        await txn.delete('journal_entry_areas', where: 'entry_id = ?', whereArgs: [id]);
      }
      for (final a in e.areaIds.toSet()) {
        await txn.insert('journal_entry_areas', {'entry_id': id, 'area_id': a});
      }
    });
  }

  Future<void> delete(int id) => db.delete('journal_entries', where: 'id = ?', whereArgs: [id]);
}

class ContactRepo extends _Repo {
  ContactRepo(super.app);

  Future<List<Contact>> all() async => (await db.rawQuery('''
        SELECT c.*, (SELECT MAX(i.date) FROM contact_interactions i WHERE i.contact_id = c.id) AS last_contacted
        FROM contacts c ORDER BY c.name COLLATE NOCASE'''))
          .map(Contact.fromMap)
          .toList();

  Future<int> save(Contact c) async {
    if (c.id == null) return db.insert('contacts', c.toMap());
    await db.update('contacts', c.toMap(), where: 'id = ?', whereArgs: [c.id]);
    return c.id!;
  }

  Future<void> delete(int id) => db.delete('contacts', where: 'id = ?', whereArgs: [id]);

  Future<void> logInteraction(int contactId, DateTime date, {String? type, String? note}) =>
      db.insert('contact_interactions', {'contact_id': contactId, 'date': ymd(date), 'type': type, 'note': note});

  Future<List<ContactInteraction>> interactionsBetween(DateTime from, DateTime to) async =>
      (await db.query('contact_interactions', where: 'date BETWEEN ? AND ?', whereArgs: [ymd(from), ymd(to)]))
          .map(ContactInteraction.fromMap)
          .toList();

  Future<int> countInteractions() async {
    final rows = await db.rawQuery('SELECT COUNT(*) AS c FROM contact_interactions');
    return (rows.first['c'] as int?) ?? 0;
  }
}

class BookRepo extends _Repo {
  BookRepo(super.app);

  Future<List<Book>> all() async => (await db.query(
        'books',
        orderBy: "CASE status WHEN 'reading' THEN 0 WHEN 'to_read' THEN 1 ELSE 2 END, finished_on DESC, id DESC",
      ))
          .map(Book.fromMap)
          .toList();

  Future<int> save(Book b) async {
    if (b.id == null) return db.insert('books', b.toMap());
    await db.update('books', b.toMap(), where: 'id = ?', whereArgs: [b.id]);
    return b.id!;
  }

  Future<void> delete(int id) => db.delete('books', where: 'id = ?', whereArgs: [id]);

  Future<int> countFinished({DateTime? from, DateTime? to}) async {
    final rows = from == null || to == null
        ? await db.rawQuery("SELECT COUNT(*) AS c FROM books WHERE status = 'finished'")
        : await db.rawQuery(
            "SELECT COUNT(*) AS c FROM books WHERE status = 'finished' AND finished_on BETWEEN ? AND ?",
            [ymd(from), ymd(to)],
          );
    return (rows.first['c'] as int?) ?? 0;
  }
}

class BadgeRepo extends _Repo {
  BadgeRepo(super.app);

  /// badge key -> earned date
  Future<Map<String, String>> all() async {
    final rows = await db.query('badges');
    return {for (final r in rows) r['badge_key'] as String: r['earned_on'] as String};
  }

  Future<void> earn(String key, DateTime date) =>
      db.insert('badges', {'badge_key': key, 'earned_on': ymd(date)}, conflictAlgorithm: ConflictAlgorithm.ignore);
}
