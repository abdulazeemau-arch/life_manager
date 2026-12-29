import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../domain/dates.dart';
import '../../services/db_service.dart';
import '../../services/health_service.dart';
import '../../services/notification_service.dart';
import '../../services/security_service.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';
import '../activities/activity_editor.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _set(WidgetRef ref, String key, String value, {bool reschedule = false}) async {
    await ref.read(reposProvider).profile.setSetting(key, value);
    await afterChange(ref, reschedule: reschedule);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pal = Pal.of(context);
    final profile = ref.watch(profileProvider).valueOrNull;
    final settings = ref.watch(settingsProvider).valueOrNull ?? const <String, String>{};
    final areas = ref.watch(areasProvider).valueOrNull ?? const <LifeArea>[];
    if (profile == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final lockOn = settings['lock_enabled'] == '1';
    final remindersOn = settings['reminders'] != '0';
    final checkinTime = settings['checkin_time'] ?? '20:00';

    Widget tile(String emoji, String title, {String? subtitle, Widget? trailing, VoidCallback? onTap}) => ListTile(
          contentPadding: EdgeInsets.zero,
          leading: EmojiAvatar(emoji),
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle, style: TextStyle(color: pal.muted, fontSize: 12)),
          trailing: trailing ?? (onTap == null ? null : const Icon(Icons.chevron_right)),
          onTap: onTap,
        );

    Future<void> saveProfile(Profile p) async {
      await ref.read(reposProvider).profile.save(p);
      await afterChange(ref);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(padding: pagePadding, children: [
        AppCard(
          child: Row(children: [
            const EmojiAvatar('🧑', size: 52),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(profile.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                Text('Since ${fmtMonthYear(profile.createdAt)} · ${profile.currency} ${currencySymbol(profile.currency).trim()}',
                    style: TextStyle(fontSize: 12, color: pal.muted)),
              ]),
            ),
            IconButton(
              tooltip: 'Edit name',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                final v = await promptText(context, 'Your name', initial: profile.name);
                if (v != null && v.trim().isNotEmpty) await saveProfile(profile.copyWith(name: v.trim()));
              },
            ),
          ]),
        ),
        const SectionLabel('Preferences'),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(children: [
            tile('💱', 'Currency', subtitle: '${profile.currency} (${currencySymbol(profile.currency).trim()})', onTap: () async {
              final c = await showDialog<String>(
                context: context,
                builder: (c) => SimpleDialog(title: const Text('Currency'), children: [
                  for (final e in currencies.entries)
                    SimpleDialogOption(onPressed: () => Navigator.pop(c, e.key), child: Text('${e.key}  ${e.value.trim()}')),
                ]),
              );
              if (c != null) await saveProfile(profile.copyWith(currency: c));
            }),
            tile('🧭', 'Core values', subtitle: profile.coreValues.isEmpty ? 'Not set' : profile.coreValues.join(' · '), onTap: () async {
              final v = await promptText(context, 'Core values (comma separated)', initial: profile.coreValues.join(', '), hint: 'Honesty, Discipline, Kindness');
              if (v != null) await saveProfile(profile.copyWith(coreValues: v.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList()));
            }),
            tile('📅', 'Week starts on',
                subtitle: (int.tryParse(settings['week_start'] ?? '') ?? DateTime.monday) == DateTime.sunday ? 'Sunday' : 'Monday',
                onTap: () => _set(ref, 'week_start', (int.tryParse(settings['week_start'] ?? '') ?? 1) == DateTime.sunday ? '${DateTime.monday}' : '${DateTime.sunday}', reschedule: true)),
            tile('🌙', 'Theme',
                subtitle: switch (settings['theme']) { 'light' => 'Light', 'dark' => 'Dark', _ => 'System' },
                onTap: () async {
                  final v = await showDialog<String>(
                    context: context,
                    builder: (c) => SimpleDialog(title: const Text('Theme'), children: [
                      for (final (k, l) in const [('system', 'System default'), ('light', 'Light'), ('dark', 'Dark')])
                        SimpleDialogOption(onPressed: () => Navigator.pop(c, k), child: Text(l)),
                    ]),
                  );
                  if (v != null) await _set(ref, 'theme', v);
                }),
          ]),
        ),
        const SectionLabel('Reminders'),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(children: [
            tile('🔔', 'Reminders',
                subtitle: 'Activities, check-in, birthdays and bills',
                trailing: Switch(
                  value: remindersOn,
                  onChanged: (v) async {
                    if (v) await NotificationService.instance.requestPermission();
                    await _set(ref, 'reminders', v ? '1' : '0', reschedule: true);
                  },
                )),
            tile('📝', 'Daily check-in reminder', subtitle: checkinTime, onTap: () async {
              final hm = parseHm(checkinTime) ?? (20, 0);
              final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: hm.$1, minute: hm.$2));
              if (t != null) await _set(ref, 'checkin_time', fmtHmParts(t.hour, t.minute), reschedule: true);
            }),
          ]),
        ),
        const SectionLabel('Life areas'),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Hidden areas stay out of your Life Wheel and Life Score.', style: TextStyle(fontSize: 12, color: pal.muted)),
            ),
            for (final a in areas)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: Text(a.icon, style: const TextStyle(fontSize: 20)),
                title: Text(a.name),
                value: a.isFocus,
                onChanged: (v) async {
                  await ref.read(reposProvider).areas.setFocus(a.id, v);
                  await afterChange(ref);
                },
              ),
          ]),
        ),
        const SectionLabel('Activities'),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(children: [
            tile('✅', 'Manage activities', subtitle: 'Edit, pause or delete', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ManageActivitiesScreen()))),
            tile('➕', 'Add activities', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AddActivityScreen()))),
            if (HealthService.supported)
              tile('❤️‍🩹', 'Import from Health', subtitle: 'Steps and sleep, last 7 days', onTap: () async {
                try {
                  final msg = await HealthService.importLast7Days(ref.read(reposProvider));
                  await afterChange(ref);
                  if (context.mounted) showSnack(context, msg);
                } catch (e) {
                  if (context.mounted) showSnack(context, 'Health import failed: $e');
                }
              }),
          ]),
        ),
        const SectionLabel('Privacy & data'),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(children: [
            tile('🔒', 'App lock',
                subtitle: lockOn ? 'PIN${settings['biometrics'] == '1' ? ' + biometrics' : ''}' : 'Off',
                trailing: Switch(
                  value: lockOn,
                  onChanged: (v) async {
                    if (v) {
                      final pin = await _askNewPin(context);
                      if (pin == null) return;
                      await SecurityService.instance.setPin(pin);
                      await _set(ref, 'lock_enabled', '1');
                    } else {
                      await SecurityService.instance.clearPin();
                      await _set(ref, 'lock_enabled', '0');
                    }
                  },
                )),
            if (lockOn)
              tile('👆', 'Unlock with biometrics',
                  trailing: Switch(
                    value: settings['biometrics'] == '1',
                    onChanged: (v) async {
                      if (v && !await SecurityService.instance.canUseBiometrics()) {
                        if (context.mounted) showSnack(context, 'Biometrics are not available on this device.');
                        return;
                      }
                      await _set(ref, 'biometrics', v ? '1' : '0');
                    },
                  )),
            if (lockOn)
              tile('🔢', 'Change PIN', onTap: () async {
                final pin = await _askNewPin(context);
                if (pin == null) return;
                await SecurityService.instance.setPin(pin);
                if (context.mounted) showSnack(context, 'PIN changed');
              }),
            tile(
              '🛡️',
              'Encryption',
              subtitle: DbService.usesSqlCipher
                  ? 'Always on · your data never leaves this device'
                  : 'Windows database is not encrypted at rest',
              trailing: DbService.usesSqlCipher
                  ? const Icon(Icons.check, color: Pal.good)
                  : Icon(Icons.warning_amber_rounded, color: pal.down),
            ),
            tile(
              '⬆️',
              'Export backup',
              subtitle: DbService.usesSqlCipher ? 'Password-protected file' : 'Unencrypted SQLite file',
              onTap: () => _export(context, ref),
            ),
            tile('⬇️', 'Restore backup', subtitle: 'Replaces all data on this device', onTap: () => _import(context, ref)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Text('Life Manager v1.0 · Offline · No account needed', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: pal.muted)),
        ),
      ]),
    );
  }

  Future<String?> _askNewPin(BuildContext context) async {
    final a = await promptText(context, 'Choose a 4-digit PIN', keyboardType: TextInputType.number, obscure: true);
    if (a == null) return null;
    if (!RegExp(r'^\d{4}$').hasMatch(a)) {
      if (context.mounted) showSnack(context, 'The PIN must be exactly 4 digits.');
      return null;
    }
    if (!context.mounted) return null;
    final b = await promptText(context, 'Repeat the PIN', keyboardType: TextInputType.number, obscure: true);
    if (b != a) {
      if (context.mounted) showSnack(context, "PINs didn't match.");
      return null;
    }
    return a;
  }

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    String? password;
    if (DbService.usesSqlCipher) {
      password = await promptText(context, 'Backup password', obscure: true, hint: 'At least 6 characters');
      if (password == null) return;
      if (password.length < 6) {
        if (context.mounted) showSnack(context, 'Use at least 6 characters.');
        return;
      }
      if (!context.mounted) return;
      final confirmation = await promptText(context, 'Repeat the password', obscure: true);
      if (confirmation != password) {
        if (context.mounted) showSnack(context, "Passwords didn't match.");
        return;
      }
    }
    try {
      final path = await DbService.exportBackup(ref.read(appDbProvider), password: password);
      if (defaultTargetPlatform == TargetPlatform.windows) {
        final destination = await FilePicker.platform.saveFile(
          dialogTitle: 'Save Life Manager backup',
          fileName: p.basename(path),
          type: FileType.custom,
          allowedExtensions: const ['lmdb'],
        );
        if (destination != null) {
          await File(path).copy(destination);
          if (context.mounted) showSnack(context, 'Backup saved. This Windows backup is not encrypted.');
        }
      } else {
        await Share.shareXFiles(
          [XFile(path)],
          subject: 'Life Manager backup',
          text: 'Life Manager backup (password protected)',
        );
      }
    } catch (e) {
      if (context.mounted) showSnack(context, 'Backup failed: $e');
    }
  }

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final ok = await confirmDialog(context, 'Restore backup?', 'All data on this device will be replaced by the backup.', confirm: 'Continue');
    if (!ok) return;
    final res = await FilePicker.platform.pickFiles(
      type: defaultTargetPlatform == TargetPlatform.windows ? FileType.custom : FileType.any,
      allowedExtensions: defaultTargetPlatform == TargetPlatform.windows ? const ['lmdb'] : null,
    );
    final path = res?.files.single.path;
    if (path == null || !context.mounted) return;
    String? password;
    if (DbService.usesSqlCipher) {
      password = await promptText(context, 'Backup password', obscure: true);
      if (password == null) return;
    }
    try {
      await DbService.importBackup(ref.read(appDbProvider), path, password: password);
      await afterChange(ref, reschedule: true);
      if (context.mounted) showSnack(context, 'Backup restored ✓');
    } catch (e) {
      if (context.mounted) showSnack(context, e is FormatException ? e.message : 'Restore failed: $e');
    }
  }
}

/// All followed activities, including paused ones.
class ManageActivitiesScreen extends ConsumerWidget {
  const ManageActivitiesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pal = Pal.of(context);
    final areas = {for (final a in ref.watch(areasProvider).valueOrNull ?? const <LifeArea>[]) a.id: a};
    return Scaffold(
      appBar: AppBar(title: const Text('Manage activities')),
      body: asyncView(ref.watch(activitiesProvider), (acts) {
        if (acts.isEmpty) {
          return const Padding(padding: pagePadding, child: EmptyHint('No activities yet.'));
        }
        return ListView(padding: pagePadding, children: [
          for (final a in acts)
            ListTile(
              leading: Text(areas[a.areaId]?.icon ?? '•', style: const TextStyle(fontSize: 20)),
              title: Text(a.title, style: TextStyle(color: a.active ? null : pal.muted)),
              subtitle: Text('${a.frequency}${a.active ? '' : ' · paused'}${a.reminderTime == null ? '' : ' · 🔔 ${a.reminderTime}'}',
                  style: TextStyle(fontSize: 12, color: pal.muted)),
              trailing: Switch(
                value: a.active,
                onChanged: (v) async {
                  await ref.read(reposProvider).activities.update(a.copyWith(active: v));
                  await afterChange(ref, reschedule: true);
                },
              ),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ActivityEditorScreen(activity: a))),
            ),
        ]);
      }),
    );
  }
}
