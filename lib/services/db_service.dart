import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_sqlcipher/sqflite.dart' as cipher;

import '../data/database.dart';
import '../domain/dates.dart';
import 'security_service.dart';

/// Opens the encrypted database and handles password-protected backup / restore.
class DbService {
  static const fileName = 'life_manager.db';

  static Future<String> dbPath() async {
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    return p.join(dir.path, fileName);
  }

  static Future<Database> _openRaw(String path, String key) => cipher.openDatabase(
        path,
        password: key,
        version: AppDatabase.schemaVersion,
        onConfigure: AppDatabase.onConfigure,
        onCreate: AppDatabase.onCreate,
      );

  static Future<AppDatabase> open() async {
    final key = await SecurityService.instance.databaseKey();
    return AppDatabase(await _openRaw(await dbPath(), key));
  }

  static String _q(String s) => s.replaceAll("'", "''");

  /// Writes an encrypted copy of the database protected by [password]; returns its path.
  static Future<String> exportBackup(AppDatabase app, String password) async {
    final tmp = await getTemporaryDirectory();
    final out = p.join(tmp.path, 'life_manager_backup_${ymd(DateTime.now())}.lmbackup');
    final f = File(out);
    if (await f.exists()) await f.delete();
    await app.db.execute("ATTACH DATABASE '${_q(out)}' AS backup KEY '${_q(password)}'");
    try {
      await app.db.rawQuery("SELECT sqlcipher_export('backup')");
    } finally {
      await app.db.execute('DETACH DATABASE backup');
    }
    return out;
  }

  /// Replaces the local database with a backup file. Throws if the password is wrong.
  static Future<void> importBackup(AppDatabase app, String backupPath, String password) async {
    final tmp = await getTemporaryDirectory();
    final work = p.join(tmp.path, 'restore_work.db');
    final workFile = File(work);
    if (await workFile.exists()) await workFile.delete();
    await File(backupPath).copy(work);

    final key = await SecurityService.instance.databaseKey();
    Database? b;
    try {
      b = await cipher.openDatabase(work, password: password, singleInstance: false);
      await b.rawQuery('SELECT COUNT(*) FROM profile');
      await b.execute("PRAGMA rekey = '${_q(key)}'");
    } catch (e) {
      throw const FormatException('Wrong password or not a Life Manager backup.');
    } finally {
      await b?.close();
    }

    final path = await dbPath();
    await app.db.close();
    await File(work).copy(path);
    await workFile.delete();
    app.replace(await _openRaw(path, key));
  }
}
