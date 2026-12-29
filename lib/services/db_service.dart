import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_sqlcipher/sqflite.dart' as cipher;

import '../data/database.dart';
import '../domain/dates.dart';
import 'security_service.dart';

/// Opens the platform database and handles backup / restore.
class DbService {
  static const fileName = 'life_manager.db';

  static bool get usesSqlCipher => defaultTargetPlatform != TargetPlatform.windows;

  static Future<String> dbPath() async {
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    return p.join(dir.path, fileName);
  }

  static Future<Database> _openRaw(String path, String? key) {
    if (defaultTargetPlatform == TargetPlatform.windows) {
      sqfliteFfiInit();
      return databaseFactoryFfi.openDatabase(path, options: AppDatabase.options);
    }
    return cipher.openDatabase(
      path,
      password: key!,
      version: AppDatabase.schemaVersion,
      onConfigure: AppDatabase.onConfigure,
      onCreate: AppDatabase.onCreate,
    );
  }

  static Future<AppDatabase> open() async {
    final key = usesSqlCipher ? await SecurityService.instance.databaseKey() : null;
    return AppDatabase(await _openRaw(await dbPath(), key));
  }

  static String _q(String s) => s.replaceAll("'", "''");

  /// Creates a backup. Mobile backups require [password]; Windows backups are unencrypted.
  static Future<String> exportBackup(AppDatabase app, {String? password}) async {
    final tmp = await getTemporaryDirectory();
    final extension = usesSqlCipher ? 'lmbackup' : 'lmdb';
    final out = p.join(tmp.path, 'life_manager_backup_${ymd(DateTime.now())}.$extension');
    final f = File(out);
    if (await f.exists()) await f.delete();
    if (!usesSqlCipher) {
      await app.db.execute("VACUUM INTO '${_q(out)}'");
      return out;
    }
    if (password == null || password.isEmpty) {
      throw ArgumentError.value(password, 'password', 'A backup password is required.');
    }
    await app.db.execute("ATTACH DATABASE '${_q(out)}' AS backup KEY '${_q(password)}'");
    try {
      await app.db.rawQuery("SELECT sqlcipher_export('backup')");
    } finally {
      await app.db.execute('DETACH DATABASE backup');
    }
    return out;
  }

  /// Replaces the local database with a backup file.
  static Future<void> importBackup(AppDatabase app, String backupPath, {String? password}) async {
    final tmp = await getTemporaryDirectory();
    final work = p.join(tmp.path, 'restore_work.db');
    final workFile = File(work);
    if (await workFile.exists()) await workFile.delete();
    await File(backupPath).copy(work);

    final key = usesSqlCipher ? await SecurityService.instance.databaseKey() : null;
    Database? b;
    try {
      if (usesSqlCipher) {
        if (password == null || password.isEmpty) {
          throw const FormatException('A backup password is required.');
        }
        b = await cipher.openDatabase(work, password: password, singleInstance: false);
      } else {
        sqfliteFfiInit();
        b = await databaseFactoryFfi.openDatabase(work);
      }
      await b.rawQuery('SELECT COUNT(*) FROM profile');
      if (usesSqlCipher) await b.execute("PRAGMA rekey = '${_q(key!)}'");
    } catch (e) {
      throw FormatException(
        usesSqlCipher ? 'Wrong password or not a Life Manager backup.' : 'Not a valid Life Manager backup.',
      );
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
