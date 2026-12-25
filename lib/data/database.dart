import 'package:sqflite_common/sqlite_api.dart';

import 'schema.dart';
import 'seed_data.dart';

/// Holds the open database. The underlying connection can be swapped (backup restore).
class AppDatabase {
  AppDatabase(this._db);

  Database _db;
  Database get db => _db;

  void replace(Database db) => _db = db;

  static const schemaVersion = 1;

  static Future<void> onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  static Future<void> onCreate(Database db, int version) async {
    final batch = db.batch();
    for (final s in schemaStatements) {
      batch.execute(s);
    }
    await batch.commit(noResult: true);
    await seedDatabase(db);
  }

  /// Options for opening with any sqflite factory (used by tests with sqflite_common_ffi).
  static OpenDatabaseOptions get options => OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: onConfigure,
        onCreate: onCreate,
      );
}
