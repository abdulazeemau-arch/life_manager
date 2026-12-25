import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../domain/dates.dart';
import '../../services/notification_service.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';

String _defaultAgg(String inputType) => switch (inputType) {
      InputType.checkbox || InputType.text => Agg.count,
      InputType.rating => Agg.avg,
      _ => Agg.sum,
    };

const _freqLabels = {Freq.daily: 'Daily', Freq.weekly: 'Weekly', Freq.monthly: 'Monthly', Freq.yearly: 'Yearly'};
const _typeLabels = {
  InputType.checkbox: 'Checkbox (done / not done)',
  InputType.number: 'Number (e.g. glasses, pages)',
  InputType.duration: 'Duration (minutes)',
  InputType.rating: 'Rating (1–5 stars)',
  InputType.money: 'Money amount',
  InputType.text: 'Short note',
};
const _aggLabels = {Agg.sum: 'Total (sum)', Agg.avg: 'Average', Agg.count: 'Count of days', Agg.last: 'Latest value'};

/// Create or edit a followed activity.
class ActivityEditorScreen extends ConsumerStatefulWidget {
  const ActivityEditorScreen({super.key, this.activity, this.draft, this.initialAreaId});

  /// Existing activity to edit.
  final UserActivity? activity;

  /// Unsaved starting point (e.g. from a template).
  final UserActivity? draft;
  final int? initialAreaId;

  @override
  ConsumerState<ActivityEditorScreen> createState() => _ActivityEditorScreenState();
}

class _ActivityEditorScreenState extends ConsumerState<ActivityEditorScreen> {
  late final TextEditingController _title, _unit, _target;
  int? _areaId;
  late String _freq, _type, _agg;
  late int _times;
  int? _dueDay, _dueMonth;
  String? _reminder;
  late bool _active;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final a = widget.activity ?? widget.draft;
    _title = TextEditingController(text: a?.title ?? '');
    _unit = TextEditingController(text: a?.unit ?? '');
    _target = TextEditingController(text: a?.target == null ? '' : formatNum(a!.target!).replaceAll(',', ''));
    _areaId = a?.areaId ?? widget.initialAreaId;
    _freq = a?.frequency ?? Freq.daily;
    _type = a?.inputType ?? InputType.checkbox;
    _agg = a?.aggType ?? _defaultAgg(_type);
    _times = a?.timesPerPeriod ?? 1;
    _dueDay = a?.dueDay;
    _dueMonth = a?.dueMonth;
    _reminder = a?.reminderTime;
    _active = a?.active ?? true;
  }

  @override
  void dispose() {
    _title.dispose();
    _unit.dispose();
    _target.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty || _areaId == null) {
      showSnack(context, 'Please enter a title and choose an area.');
      return;
    }
    setState(() => _saving = true);
    final repos = ref.read(reposProvider);
    final target = double.tryParse(_target.text.trim());
    final unit = _unit.text.trim();
    final base = widget.activity;
    final a = UserActivity(
      id: base?.id,
      templateId: base?.templateId ?? widget.draft?.templateId,
      areaId: _areaId!,
      title: title,
      frequency: _freq,
      timesPerPeriod: _freq == Freq.weekly ? _times : 1,
      inputType: _type,
      unit: unit.isEmpty ? (_type == InputType.duration ? 'min' : null) : unit,
      target: (_type == InputType.checkbox || _type == InputType.text) ? null : target,
      aggType: _agg,
      dueDay: (_freq == Freq.monthly || _freq == Freq.yearly) ? _dueDay : null,
      dueMonth: _freq == Freq.yearly ? _dueMonth : null,
      reminderTime: _reminder,
      active: _active,
      createdAt: base?.createdAt ?? DateTime.now(),
    );
    if (base == null) {
      await repos.activities.add(a);
    } else {
      await repos.activities.update(a);
    }
    if (_reminder != null) await NotificationService.instance.requestPermission();
    await afterChange(ref, reschedule: true);
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _delete() async {
    final a = widget.activity;
    if (a == null) return;
    final ok = await confirmDialog(context, 'Delete activity?', 'This removes "${a.title}" and all of its history. To keep history, pause it instead.');
    if (!ok) return;
    await ref.read(reposProvider).activities.delete(a.id!);
    await afterChange(ref, reschedule: true);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final areas = ref.watch(areasProvider).valueOrNull ?? const <LifeArea>[];
    if (_areaId == null && areas.isNotEmpty) _areaId = areas.first.id;
    final pal = Pal.of(context);
    final showTarget = _type != InputType.checkbox && _type != InputType.text;
    final periodic = _freq == Freq.monthly || _freq == Freq.yearly;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.activity == null ? 'New activity' : 'Edit activity'),
        actions: [
          if (widget.activity != null) IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: _delete),
        ],
      ),
      body: ListView(
        padding: pagePadding,
        children: [
          TextField(controller: _title, decoration: const InputDecoration(labelText: 'Title'), textCapitalization: TextCapitalization.sentences),
          const SizedBox(height: 10),
          if (areas.isNotEmpty)
            LabeledDropdown<int>(
              label: 'Life area',
              value: _areaId ?? areas.first.id,
              items: {for (final a in areas) a.id: '${a.icon} ${a.name}'},
              onChanged: (v) => setState(() => _areaId = v),
            ),
          LabeledDropdown<String>(label: 'How often', value: _freq, items: _freqLabels, onChanged: (v) => setState(() => _freq = v)),
          if (_freq == Freq.weekly)
            AppCard(
              child: Row(children: [
                const Expanded(child: Text('Times per week')),
                IconButton(onPressed: _times > 1 ? () => setState(() => _times--) : null, icon: const Icon(Icons.remove_circle_outline)),
                Text('$_times', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                IconButton(onPressed: _times < 7 ? () => setState(() => _times++) : null, icon: const Icon(Icons.add_circle_outline)),
              ]),
            ),
          LabeledDropdown<String>(
            label: 'How to log it',
            value: _type,
            items: _typeLabels,
            onChanged: (v) => setState(() {
              _type = v;
              _agg = _defaultAgg(v);
              if (v == InputType.duration && _unit.text.isEmpty) _unit.text = 'min';
            }),
          ),
          if (showTarget) ...[
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _target,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Target (optional)'),
                ),
              ),
              const SizedBox(width: 10),
              if (_type != InputType.money && _type != InputType.rating)
                Expanded(child: TextField(controller: _unit, decoration: const InputDecoration(labelText: 'Unit (e.g. pages)'))),
            ]),
            const SizedBox(height: 10),
            LabeledDropdown<String>(label: 'Summarize over a period as', value: _agg, items: _aggLabels, onChanged: (v) => setState(() => _agg = v)),
          ],
          if (periodic) ...[
            if (_freq == Freq.yearly)
              LabeledDropdown<int>(
                label: 'Due month',
                value: _dueMonth ?? 12,
                items: {for (var m = 1; m <= 12; m++) m: monthLong[m - 1]},
                onChanged: (v) => setState(() => _dueMonth = v),
              ),
            LabeledDropdown<int>(
              label: 'Due day',
              value: _dueDay ?? 0,
              items: {0: 'End of ${_freq == Freq.monthly ? 'month' : 'the month'}', for (var d = 1; d <= 31; d++) d: '$d'},
              onChanged: (v) => setState(() => _dueDay = v == 0 ? null : v),
            ),
          ],
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.notifications_outlined),
                title: const Text('Reminder'),
                subtitle: Text(_reminder == null
                    ? (periodic ? 'On the due day at 09:00' : 'Off')
                    : '${_reminder!}${periodic ? ' on the due day' : _freq == Freq.weekly ? ' on the first day of the week' : ' every day'}'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (_reminder != null) IconButton(tooltip: 'Remove reminder', icon: const Icon(Icons.close), onPressed: () => setState(() => _reminder = null)),
                  const Icon(Icons.chevron_right),
                ]),
                onTap: () async {
                  final hm = parseHm(_reminder) ?? (8, 0);
                  final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: hm.$1, minute: hm.$2));
                  if (t != null) setState(() => _reminder = fmtHmParts(t.hour, t.minute));
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Active'),
                subtitle: Text(_active ? 'Shown in your lists and scores' : 'Paused: history is kept', style: TextStyle(color: pal.muted)),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          FilledButton(onPressed: _saving ? null : _save, child: Text(widget.activity == null ? 'Add activity' : 'Save changes')),
        ],
      ),
    );
  }
}

/// Pick suggested activities (templates) for an area, or create a custom one.
class AddActivityScreen extends ConsumerStatefulWidget {
  const AddActivityScreen({super.key, this.initialAreaId});
  final int? initialAreaId;

  @override
  ConsumerState<AddActivityScreen> createState() => _AddActivityScreenState();
}

class _AddActivityScreenState extends ConsumerState<AddActivityScreen> {
  int? _areaId;

  @override
  Widget build(BuildContext context) {
    final areas = ref.watch(areasProvider).valueOrNull ?? const <LifeArea>[];
    final followed = ref.watch(activitiesProvider).valueOrNull ?? const <UserActivity>[];
    final areaId = _areaId ?? widget.initialAreaId ?? (areas.isEmpty ? null : areas.first.id);
    final pal = Pal.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Add activity')),
      body: areaId == null
          ? const SizedBox()
          : FutureBuilder<List<ActivityTemplate>>(
              future: ref.read(reposProvider).activities.templates(areaId: areaId),
              builder: (context, snap) {
                final templates = snap.data ?? const <ActivityTemplate>[];
                final followedTemplateIds = followed.map((a) => a.templateId).whereType<int>().toSet();
                return ListView(
                  padding: pagePadding,
                  children: [
                    SizedBox(
                      height: 42,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (final a in areas)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text('${a.icon} ${a.name}'),
                                selected: a.id == areaId,
                                onSelected: (_) => setState(() => _areaId = a.id),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Create a custom activity'),
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ActivityEditorScreen(initialAreaId: areaId))),
                    ),
                    for (final f in Freq.all)
                      if (templates.any((t) => t.frequency == f)) ...[
                        SectionLabel(_freqLabels[f]!),
                        AppCard(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                          child: Column(children: [
                            for (final t in templates.where((t) => t.frequency == f))
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(t.title),
                                subtitle: t.defaultTarget == null ? null : Text('Target ${formatValue(t.defaultTarget!, t.unit)}', style: TextStyle(color: pal.muted)),
                                trailing: followedTemplateIds.contains(t.id)
                                    ? const StatusPill(StatusKind.good, 'Following')
                                    : Row(mainAxisSize: MainAxisSize.min, children: [
                                        IconButton(
                                          tooltip: 'Customize',
                                          icon: const Icon(Icons.tune),
                                          onPressed: () => Navigator.of(context).push(
                                            MaterialPageRoute(builder: (_) => ActivityEditorScreen(draft: t.toUserActivity())),
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Follow',
                                          icon: Icon(Icons.add_circle, color: pal.accent),
                                          onPressed: () async {
                                            await ref.read(reposProvider).activities.add(t.toUserActivity());
                                            await afterChange(ref, reschedule: true);
                                            if (context.mounted) showSnack(context, 'Following "${t.title}"');
                                          },
                                        ),
                                      ]),
                              ),
                          ]),
                        ),
                      ],
                  ],
                );
              },
            ),
    );
  }
}
