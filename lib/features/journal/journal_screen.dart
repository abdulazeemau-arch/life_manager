import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../domain/dates.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';

const journalPrompts = [
  "What is one small win you're proud of today?",
  'What drained your energy today, and what gave you energy?',
  'Who are you grateful for right now, and why?',
  'What did you learn today?',
  'What would make tomorrow great?',
  'Which value did you live by today?',
  'What is something you are avoiding? What is the first small step?',
  'How did you take care of your body today?',
  'What conversation went well today?',
  'If today were a chapter in your life, what would it be called?',
];

String promptOfTheDay(DateTime d) => journalPrompts[daysBetween(DateTime(d.year, 1, 1), d) % journalPrompts.length];

final journalProvider = FutureProvider<List<JournalEntry>>((ref) async {
  ref.watch(revisionProvider);
  return ref.watch(reposProvider).journal.list();
});

class JournalScreen extends ConsumerStatefulWidget {
  const JournalScreen({super.key, this.initialAreaId});
  final int? initialAreaId;

  @override
  ConsumerState<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends ConsumerState<JournalScreen> {
  final _text = TextEditingController();
  late Set<int> _tags;
  bool _usePrompt = true;
  JournalEntry? _editing;

  @override
  void initState() {
    super.initState();
    _tags = {if (widget.initialAreaId != null) widget.initialAreaId!};
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    final e = _editing;
    await ref.read(reposProvider).journal.save(JournalEntry(
          id: e?.id,
          date: e?.date ?? ymd(today()),
          prompt: e?.prompt ?? (_usePrompt ? promptOfTheDay(today()) : null),
          text: text,
          createdAt: e?.createdAt ?? DateTime.now(),
          areaIds: _tags.toList(),
        ));
    _text.clear();
    setState(() {
      _editing = null;
      _tags = {};
    });
    await afterChange(ref);
    if (mounted) showSnack(context, 'Entry saved ✓');
  }

  void _edit(JournalEntry e) => setState(() {
        _editing = e;
        _text.text = e.text;
        _tags = e.areaIds.toSet();
      });

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    final areas = ref.watch(areasProvider).valueOrNull ?? const <LifeArea>[];
    final byId = {for (final a in areas) a.id: a};
    return Scaffold(
      appBar: AppBar(title: const Text('Journal')),
      body: ListView(padding: pagePadding, children: [
        AppCard(
          color: pal.accentSoft,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_editing == null ? '✍️ Prompt of the day' : '✏️ Editing entry from ${fmtMonthDay(parseYmd(_editing!.date))}',
                style: TextStyle(fontSize: 12, color: pal.text2)),
            if (_editing == null) ...[
              const SizedBox(height: 4),
              Text(promptOfTheDay(today()), style: const TextStyle(fontWeight: FontWeight.w700)),
              Row(children: [
                Checkbox(value: _usePrompt, onChanged: (v) => setState(() => _usePrompt = v ?? true)),
                const Text('Answer this prompt', style: TextStyle(fontSize: 12)),
              ]),
            ],
            const SizedBox(height: 6),
            TextField(controller: _text, minLines: 3, maxLines: 10, decoration: const InputDecoration(hintText: 'Write freely…'), textCapitalization: TextCapitalization.sentences),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final a in areas)
                FilterChip(
                  label: Text(a.icon),
                  tooltip: a.name,
                  selected: _tags.contains(a.id),
                  onSelected: (v) => setState(() => v ? _tags.add(a.id) : _tags.remove(a.id)),
                ),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              if (_editing != null)
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => setState(() {
                      _editing = null;
                      _text.clear();
                      _tags = {};
                    }),
                    child: const Text('Cancel'),
                  ),
                ),
              if (_editing != null) const SizedBox(width: 8),
              Expanded(child: FilledButton(onPressed: _save, child: Text(_editing == null ? 'Save entry' : 'Update entry'))),
            ]),
          ]),
        ),
        const SectionLabel('Recent'),
        asyncView(ref.watch(journalProvider), (entries) {
          if (entries.isEmpty) return const EmptyHint('Your entries will appear here.');
          return Column(children: [
            for (final e in entries)
              AppCard(
                onTap: () => _edit(e),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text(fmtDayLong(parseYmd(e.date)), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    const Spacer(),
                    Text(e.areaIds.map((id) => byId[id]?.icon ?? '').join(' ')),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.delete_outline, size: 18),
                      onPressed: () async {
                        if (!await confirmDialog(context, 'Delete entry?', 'This cannot be undone.')) return;
                        await ref.read(reposProvider).journal.delete(e.id!);
                        await afterChange(ref);
                      },
                    ),
                  ]),
                  if (e.prompt != null) Text(e.prompt!, style: TextStyle(fontSize: 12, color: pal.muted, fontStyle: FontStyle.italic)),
                  const SizedBox(height: 4),
                  Text(e.text, style: TextStyle(fontSize: 14, color: pal.text2)),
                ]),
              ),
          ]);
        }),
      ]),
    );
  }
}
