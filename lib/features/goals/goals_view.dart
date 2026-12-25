import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../domain/dates.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';

class GoalView {
  GoalView(this.goal, this.milestones, this.linkedValueCents);
  final Goal goal;
  final List<Milestone> milestones;

  /// Current value of linked investments (cents), if any are linked.
  final int? linkedValueCents;

  double get current => linkedValueCents != null ? linkedValueCents! / 100 : goal.currentValue;

  double get progress {
    if (goal.status == GoalStatus.done) return 1;
    final t = goal.targetValue;
    if (t != null && t > 0) return (current / t).clamp(0, 1).toDouble();
    if (milestones.isNotEmpty) return milestones.where((m) => m.done).length / milestones.length;
    return 0;
  }
}

final goalsProvider = FutureProvider<List<GoalView>>((ref) async {
  ref.watch(revisionProvider);
  final r = ref.watch(reposProvider);
  final goals = await r.goals.all();
  final ms = await r.goals.allMilestones();
  final linked = <int, int>{};
  for (final i in await r.investments.investments()) {
    if (i.goalId != null) linked[i.goalId!] = (linked[i.goalId!] ?? 0) + i.valueCents;
  }
  return [for (final g in goals) GoalView(g, ms[g.id] ?? const [], linked[g.id])];
});

String goalValueText(GoalView v, String currency) {
  final g = v.goal;
  final isMoney = v.linkedValueCents != null || g.unit == currency || g.unit == currencySymbol(currency).trim();
  String fmt(double x) => isMoney ? formatMoney((x * 100).round(), currency) : formatValue(x, g.unit);
  if (g.targetValue != null) return '${fmt(v.current)} / ${fmt(g.targetValue!)}';
  if (v.milestones.isNotEmpty) return '${v.milestones.where((m) => m.done).length} / ${v.milestones.length} milestones';
  return '';
}

class GoalsView extends ConsumerWidget {
  const GoalsView({super.key, this.areaId});

  /// When set, only goals of this area are shown (compact).
  final int? areaId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final areas = {for (final a in ref.watch(areasProvider).valueOrNull ?? const <LifeArea>[]) a.id: a};
    final currency = ref.watch(currencyProvider);
    return asyncView(ref.watch(goalsProvider), (list) {
      final goals = areaId == null ? list : list.where((g) => g.goal.areaId == areaId).toList();
      if (goals.isEmpty) {
        return AppCard(
          child: EmptyHint(
            areaId == null ? 'No goals yet. Set a measurable goal and break it into milestones.' : 'No goals in this area yet.',
            actionLabel: 'New goal',
            onAction: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => GoalEditorScreen(initialAreaId: areaId))),
          ),
        );
      }
      return Column(children: [for (final g in goals) _GoalCard(view: g, area: areas[g.goal.areaId], currency: currency)]);
    });
  }
}

class _GoalCard extends ConsumerWidget {
  const _GoalCard({required this.view, required this.area, required this.currency});
  final GoalView view;
  final LifeArea? area;
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pal = Pal.of(context);
    final g = view.goal;
    final done = g.status == GoalStatus.done;
    final dropped = g.status == GoalStatus.dropped;
    final deadline = g.deadline == null ? null : parseYmd(g.deadline!);
    final overdue = deadline != null && !done && !dropped && deadline.isBefore(today());
    return Opacity(
      opacity: dropped ? 0.5 : 1,
      child: AppCard(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => GoalEditorScreen(goal: g))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(area?.icon ?? '🎯', style: const TextStyle(fontSize: 20)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(g.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                if (goalValueText(view, currency).isNotEmpty) Text(goalValueText(view, currency), style: TextStyle(fontSize: 12, color: pal.muted)),
              ]),
            ),
            if (done) const StatusPill(StatusKind.good, 'Done') else Text(formatPct(view.progress), style: const TextStyle(fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 10),
          ProgressBar(view.progress),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: Text(
                deadline == null ? 'No deadline' : 'Deadline ${fmtMonthDay(deadline)}, ${deadline.year}',
                style: TextStyle(fontSize: 12, color: overdue ? Pal.critical : pal.muted),
              ),
            ),
            if (overdue) const StatusPill(StatusKind.warning, 'Past deadline'),
          ]),
          if (view.milestones.isNotEmpty) ...[
            const SizedBox(height: 6),
            for (final m in view.milestones)
              InkWell(
                onTap: () async {
                  await ref.read(reposProvider).goals.setMilestoneDone(m.id, !m.done);
                  await afterChange(ref);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    Icon(m.done ? Icons.check_box : Icons.check_box_outline_blank, size: 20, color: m.done ? Pal.good : pal.axis),
                    const SizedBox(width: 8),
                    Expanded(child: Text(m.title, style: TextStyle(fontSize: 13, decoration: m.done ? TextDecoration.lineThrough : null))),
                  ]),
                ),
              ),
          ],
        ]),
      ),
    );
  }
}

class GoalEditorScreen extends ConsumerStatefulWidget {
  const GoalEditorScreen({super.key, this.goal, this.initialAreaId});
  final Goal? goal;
  final int? initialAreaId;

  @override
  ConsumerState<GoalEditorScreen> createState() => _GoalEditorScreenState();
}

class _GoalEditorScreenState extends ConsumerState<GoalEditorScreen> {
  late final TextEditingController _title, _target, _current, _unit, _newMilestones;
  int? _areaId;
  DateTime? _deadline;
  late String _status;

  @override
  void initState() {
    super.initState();
    final g = widget.goal;
    _title = TextEditingController(text: g?.title ?? '');
    _target = TextEditingController(text: g?.targetValue == null ? '' : formatNum(g!.targetValue!).replaceAll(',', ''));
    _current = TextEditingController(text: g == null ? '' : formatNum(g.currentValue).replaceAll(',', ''));
    _unit = TextEditingController(text: g?.unit ?? '');
    _newMilestones = TextEditingController();
    _areaId = g?.areaId ?? widget.initialAreaId;
    _deadline = g?.deadline == null ? null : parseYmd(g!.deadline!);
    _status = g?.status ?? GoalStatus.active;
  }

  @override
  void dispose() {
    for (final c in [_title, _target, _current, _unit, _newMilestones]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty || _areaId == null) {
      showSnack(context, 'Please enter a title and choose an area.');
      return;
    }
    final r = ref.read(reposProvider);
    final base = widget.goal;
    final g = Goal(
      id: base?.id,
      areaId: _areaId!,
      title: _title.text.trim(),
      targetValue: double.tryParse(_target.text.trim()),
      currentValue: double.tryParse(_current.text.trim()) ?? 0,
      unit: _unit.text.trim().isEmpty ? null : _unit.text.trim(),
      deadline: _deadline == null ? null : ymd(_deadline!),
      status: _status,
      createdAt: base?.createdAt ?? DateTime.now(),
    );
    final id = await r.goals.save(g);
    for (final line in _newMilestones.text.split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty)) {
      await r.goals.addMilestone(id, line);
    }
    await afterChange(ref);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final g = widget.goal;
    if (g == null) return;
    if (!await confirmDialog(context, 'Delete goal?', 'This deletes "${g.title}" and its milestones.')) return;
    await ref.read(reposProvider).goals.delete(g.id!);
    await afterChange(ref);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final areas = ref.watch(areasProvider).valueOrNull ?? const <LifeArea>[];
    if (_areaId == null && areas.isNotEmpty) _areaId = areas.first.id;
    final g = widget.goal;
    final milestones = g == null ? const <Milestone>[] : (ref.watch(goalsProvider).valueOrNull ?? const <GoalView>[]).where((v) => v.goal.id == g.id).expand((v) => v.milestones).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(g == null ? 'New goal' : 'Edit goal'),
        actions: [if (g != null) IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: _delete)],
      ),
      body: ListView(padding: pagePadding, children: [
        TextField(controller: _title, decoration: const InputDecoration(labelText: 'Goal (e.g. Run a 10K)'), textCapitalization: TextCapitalization.sentences),
        const SizedBox(height: 10),
        if (areas.isNotEmpty)
          LabeledDropdown<int>(
            label: 'Life area',
            value: _areaId ?? areas.first.id,
            items: {for (final a in areas) a.id: '${a.icon} ${a.name}'},
            onChanged: (v) => setState(() => _areaId = v),
          ),
        Row(children: [
          Expanded(child: TextField(controller: _current, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Current'))),
          const SizedBox(width: 8),
          Expanded(child: TextField(controller: _target, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Target'))),
          const SizedBox(width: 8),
          Expanded(child: TextField(controller: _unit, decoration: const InputDecoration(labelText: 'Unit'))),
        ]),
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 10),
          child: Text('Tip: link an investment to a goal (Money → Investment) to track savings goals automatically.',
              style: TextStyle(fontSize: 12, color: Pal.of(context).muted)),
        ),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_outlined),
            title: const Text('Deadline'),
            subtitle: Text(_deadline == null ? 'None' : fmtDayLong(_deadline!)),
            trailing: _deadline == null ? const Icon(Icons.chevron_right) : IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _deadline = null)),
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _deadline ?? addDays(today(), 30),
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (d != null) setState(() => _deadline = d);
            },
          ),
        ),
        LabeledDropdown<String>(
          label: 'Status',
          value: _status,
          items: const {GoalStatus.active: 'Active', GoalStatus.done: 'Done 🎉', GoalStatus.dropped: 'Dropped'},
          onChanged: (v) => setState(() => _status = v),
        ),
        const SectionLabel('Milestones'),
        if (milestones.isNotEmpty)
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Column(children: [
              for (final m in milestones)
                CheckboxListTile(
                  value: m.done,
                  title: Text(m.title),
                  controlAffinity: ListTileControlAffinity.leading,
                  secondary: IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () async {
                      await ref.read(reposProvider).goals.deleteMilestone(m.id);
                      await afterChange(ref);
                    },
                  ),
                  onChanged: (v) async {
                    await ref.read(reposProvider).goals.setMilestoneDone(m.id, v ?? false);
                    await afterChange(ref);
                  },
                ),
            ]),
          ),
        TextField(
          controller: _newMilestones,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(labelText: 'Add milestones (one per line)'),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _save, child: Text(g == null ? 'Create goal' : 'Save goal')),
      ]),
    );
  }
}
