import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'data/repos.dart';
import 'services/db_service.dart';
import 'services/notification_service.dart';
import 'services/security_service.dart';
import 'state/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = await DbService.open();
  final repos = Repos(db);
  await NotificationService.instance.init();

  final settings = await repos.profile.settings();
  final lockEnabled = settings['lock_enabled'] == '1' && await SecurityService.instance.hasPin();

  // Refresh one-off reminders (bills) on every launch.
  if (await repos.profile.get() != null) {
    await NotificationService.instance.rescheduleAll(repos);
  }

  runApp(ProviderScope(
    overrides: [
      appDbProvider.overrideWithValue(db),
      lockedProvider.overrideWith((ref) => lockEnabled),
    ],
    child: const LifeManagerApp(),
  ));
}
