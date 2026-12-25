import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../domain/dates.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';

final contactsProvider = FutureProvider<List<Contact>>((ref) async {
  ref.watch(revisionProvider);
  return ref.watch(reposProvider).contacts.all();
});

const _relations = {
  'family': '👪 Family',
  'partner': '💑 Partner',
  'friend': '🧑‍🤝‍🧑 Friend',
  'mentor': '🧭 Mentor',
  'colleague': '💼 Colleague',
  'other': '🙂 Other',
};

String _relationEmoji(String? r) => (_relations[r] ?? '🙂').split(' ').first;

/// People list with "last contacted", catch-up frequency and birthdays.
class ContactsCard extends ConsumerWidget {
  const ContactsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pal = Pal.of(context);
    final t = today();
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CardHeader('People', trailing: TextButton(onPressed: () => showContactEditor(context, ref), child: const Text('Add'))),
        asyncView(ref.watch(contactsProvider), (list) {
          if (list.isEmpty) return const EmptyHint('Add the people who matter to get catch-up and birthday reminders.');
          final sorted = [...list]..sort((a, b) {
              final oa = a.isOverdue(t) ? 0 : 1, ob = b.isOverdue(t) ? 0 : 1;
              return oa != ob ? oa.compareTo(ob) : a.name.toLowerCase().compareTo(b.name.toLowerCase());
            });
          return Column(children: [
            for (final c in sorted)
              InkWell(
                onTap: () => _actions(context, ref, c),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(children: [
                    EmojiAvatar(_relationEmoji(c.relation)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(c.name, style: const TextStyle(fontWeight: FontWeight.w500)),
                        Text(_meta(c, t), style: TextStyle(fontSize: 12, color: pal.muted)),
                      ]),
                    ),
                    _status(c, t),
                  ]),
                ),
              ),
          ]);
        }),
      ]),
    );
  }

  String _meta(Contact c, DateTime t) {
    final since = c.daysSinceContact(t);
    final parts = <String>[
      since == null ? 'Not contacted yet' : (since == 0 ? 'Contacted today' : '$since days ago'),
      if (c.contactEveryDays != null) 'every ${c.contactEveryDays}d',
    ];
    final b = c.daysToBirthday(t);
    if (b != null && b <= 30) parts.add(b == 0 ? '🎂 Birthday today!' : '🎂 in $b days');
    return parts.join(' · ');
  }

  Widget _status(Contact c, DateTime t) {
    final b = c.daysToBirthday(t);
    if (b != null && b <= 7) return StatusPill(StatusKind.warning, b == 0 ? 'Birthday' : 'In $b days');
    if (c.isOverdue(t)) return const StatusPill(StatusKind.warning, 'Overdue');
    if (c.contactEveryDays != null) return const StatusPill(StatusKind.good, 'On track');
    return const SizedBox();
  }

  void _actions(BuildContext context, WidgetRef ref, Contact c) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(c.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (final (type, label) in const [('call', '📞 Log a call'), ('message', '💬 Log a message'), ('meet', '🤝 Log a meet-up')])
            ListTile(
              title: Text(label),
              onTap: () async {
                Navigator.pop(sheet);
                await ref.read(reposProvider).contacts.logInteraction(c.id!, today(), type: type);
                await afterChange(ref);
                if (context.mounted) showSnack(context, 'Logged a $type with ${c.name}');
              },
            ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Edit'),
            onTap: () {
              Navigator.pop(sheet);
              showContactEditor(context, ref, contact: c);
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: const Text('Delete'),
            onTap: () async {
              Navigator.pop(sheet);
              if (await confirmDialog(context, 'Delete ${c.name}?', 'Their catch-up history is deleted too.')) {
                await ref.read(reposProvider).contacts.delete(c.id!);
                await afterChange(ref, reschedule: true);
              }
            },
          ),
        ]),
      ),
    );
  }
}

Future<void> showContactEditor(BuildContext context, WidgetRef ref, {Contact? contact}) async {
  final name = TextEditingController(text: contact?.name ?? '');
  final every = TextEditingController(text: contact?.contactEveryDays?.toString() ?? '');
  var relation = contact?.relation ?? 'friend';
  var birthday = contact?.birthdayMonthDay;
  final saved = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => AlertDialog(
        title: Text(contact == null ? 'Add person' : 'Edit person'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, autofocus: contact == null, decoration: const InputDecoration(labelText: 'Name'), textCapitalization: TextCapitalization.words),
            const SizedBox(height: 10),
            LabeledDropdown<String>(label: 'Relation', value: relation, items: _relations, onChanged: (v) => setState(() => relation = v)),
            TextField(controller: every, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Catch up every … days (optional)')),
            const SizedBox(height: 6),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Text('🎂', style: TextStyle(fontSize: 20)),
              title: Text(birthday == null ? 'Add birthday' : 'Birthday ${monthShort[birthday!.$1 - 1]} ${birthday!.$2}'),
              trailing: birthday == null ? null : IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => birthday = null)),
              onTap: () async {
                final d = await showDatePicker(
                  context: c,
                  initialDate: birthday == null ? DateTime(2000, 1, 1) : DateTime(2000, birthday!.$1, birthday!.$2),
                  firstDate: DateTime(1900),
                  lastDate: DateTime(2100),
                  helpText: 'Birthday (year is ignored)',
                );
                if (d != null) setState(() => birthday = (d.month, d.day));
              },
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save')),
        ],
      ),
    ),
  );
  if (saved != true || name.text.trim().isEmpty) return;
  final b = birthday;
  await ref.read(reposProvider).contacts.save(Contact(
        id: contact?.id,
        name: name.text.trim(),
        relation: relation,
        birthday: b == null ? null : '${b.$1.toString().padLeft(2, '0')}-${b.$2.toString().padLeft(2, '0')}',
        contactEveryDays: int.tryParse(every.text.trim()),
      ));
  await afterChange(ref, reschedule: true);
}
