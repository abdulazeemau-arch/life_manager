import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../domain/dates.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';

final prioritiesProvider = FutureProvider.family<List<DailyPriority>, DateTime>((ref, d) async {
  ref.watch(revisionProvider);
  return ref.watch(reposProvider).priorities.forDate(d);
});

/// Today's top priorities with an Eisenhower (important / urgent) view.
class PrioritiesScreen extends ConsumerStatefulWidget {
  const PrioritiesScreen({super.key});

  @override
  ConsumerState<PrioritiesScreen> createState() => _PrioritiesScreenState();
}

class _PrioritiesScreenState extends ConsumerState<PrioritiesScreen> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final t = _ctrl.text.trim();
    if (t.isEmpty) return;
    await ref.read(reposProvider).priorities.add(DailyPriority(date: ymd(today()), title: t));
    _ctrl.clear();
    await afterChange(ref);
  }

  Future<void> _update(DailyPriority p) async {
    await ref.read(reposProvider).priorities.update(p);
    await afterChange(ref);
  }

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    final day = today();
    return Scaffold(
      appBar: AppBar(title: const Text("Today's priorities")),
      body: asyncView(ref.watch(prioritiesProvider(day)), (list) {
        Widget quadrant(String title, String hint, Color tint, bool important, bool urgent) {
          final items = list.where((p) => p.important == important && p.urgent == urgent).toList();
          return Expanded(
            child: Container(
              margin: const EdgeInsets.all(4),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(12), border: Border.all(color: pal.border)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                Text(hint, style: TextStyle(fontSize: 11, color: pal.text2)),
                const SizedBox(height: 6),
                for (final p in items)
                  Text('${p.done ? '✅' : '•'} ${p.title}', style: TextStyle(fontSize: 12, decoration: p.done ? TextDecoration.lineThrough : null)),
                if (items.isEmpty) Text('—', style: TextStyle(color: pal.muted)),
              ]),
            ),
          );
        }

        return ListView(padding: pagePadding, children: [
          Text(fmtDayLong(day), style: TextStyle(color: pal.text2)),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: TextField(controller: _ctrl, decoration: const InputDecoration(hintText: 'Add a priority'), onSubmitted: (_) => _add())),
            const SizedBox(width: 8),
            IconButton.filled(onPressed: _add, icon: const Icon(Icons.add)),
          ]),
          const SizedBox(height: 12),
          AppCard(
            child: Column(children: [
              if (list.isEmpty) const EmptyHint('Pick up to 3 things that would make today a success.'),
              for (final p in list)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    Checkbox(value: p.done, onChanged: (v) => _update(p.copyWith(done: v ?? false))),
                    Expanded(child: Text(p.title, style: TextStyle(decoration: p.done ? TextDecoration.lineThrough : null))),
                    IconButton(
                      tooltip: p.important ? 'Important' : 'Not important',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(p.important ? Icons.star : Icons.star_border, color: p.important ? Pal.warning : pal.muted),
                      onPressed: () => _update(p.copyWith(important: !p.important)),
                    ),
                    IconButton(
                      tooltip: p.urgent ? 'Urgent' : 'Not urgent',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(p.urgent ? Icons.bolt : Icons.bolt_outlined, color: p.urgent ? Pal.critical : pal.muted),
                      onPressed: () => _update(p.copyWith(urgent: !p.urgent)),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () async {
                        await ref.read(reposProvider).priorities.delete(p.id!);
                        await afterChange(ref);
                      },
                    ),
                  ]),
                ),
            ]),
          ),
          const SectionLabel('Eisenhower matrix'),
          Text('⭐ = important · ⚡ = urgent', style: TextStyle(fontSize: 12, color: pal.muted)),
          const SizedBox(height: 6),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              quadrant('Do first', 'Important · urgent', Pal.critical.withAlpha(20), true, true),
              quadrant('Schedule', 'Important · not urgent', pal.accentSoft, true, false),
            ]),
          ),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              quadrant('Delegate', 'Not important · urgent', Pal.warning.withAlpha(30), false, true),
              quadrant('Drop', 'Not important · not urgent', pal.grid.withAlpha(120), false, false),
            ]),
          ),
        ]);
      }),
    );
  }
}
