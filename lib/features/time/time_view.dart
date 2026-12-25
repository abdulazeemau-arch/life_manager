import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../data/repos.dart';
import '../../domain/dates.dart';
import '../../shared/charts.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';

/// Work / rest balance over the last 7 days.
class BalanceInfo {
  BalanceInfo({required this.workMin, required this.restMin, required this.avgStress, required this.kind, required this.label});
  final int workMin, restMin;
  final double? avgStress;
  final StatusKind kind;
  final String label;
}

Future<BalanceInfo> computeBalance(Repos r, List<LifeArea> areas) async {
  final t = today();
  final from = addDays(t, -6);
  final entries = await r.time.entriesForDays(from, t);
  int? idOf(String k) => areas.where((a) => a.key == k).map((a) => a.id).firstOrNull;
  final career = idOf('career'), rest = idOf('rest');
  final work = entries.where((e) => e.areaId == career).fold<int>(0, (s, e) => s + e.minutes);
  final restMin = entries.where((e) => e.areaId == rest).fold<int>(0, (s, e) => s + e.minutes);
  final stresses = (await r.checkIns.between(from, t)).map((c) => c.stress).whereType<int>().toList();
  final stress = stresses.isEmpty ? null : stresses.reduce((a, b) => a + b) / stresses.length;
  if ((work > 50 * 60 && restMin < 5 * 60) || (stress != null && stress >= 4)) {
    return BalanceInfo(workMin: work, restMin: restMin, avgStress: stress, kind: StatusKind.critical, label: 'Burnout risk');
  }
  if (work > 45 * 60 || (work > 0 && restMin < 7 * 60) || (stress != null && stress >= 3.5)) {
    return BalanceInfo(workMin: work, restMin: restMin, avgStress: stress, kind: StatusKind.warning, label: 'Watch balance');
  }
  return BalanceInfo(workMin: work, restMin: restMin, avgStress: stress, kind: StatusKind.good, label: 'Balanced');
}

class BalanceCard extends StatelessWidget {
  const BalanceCard({super.key, required this.info});
  final BalanceInfo info;

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CardHeader('Balance', subtitle: 'last 7 days', trailing: Padding(padding: const EdgeInsets.only(left: 8), child: StatusPill(info.kind, info.label))),
        Text(
          '💼 Work ${formatMinutes(info.workMin)} · 🌴 Rest ${formatMinutes(info.restMin)}'
          '${info.avgStress == null ? '' : ' · 😣 Stress ${info.avgStress!.toStringAsFixed(1)}/5'}',
          style: TextStyle(fontSize: 13, color: pal.text2),
        ),
        if (info.kind != StatusKind.good)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Plan some rest: a walk, a hobby or an early night.', style: TextStyle(fontSize: 12, color: pal.muted)),
          ),
      ]),
    );
  }
}

class TimeBucket {
  TimeBucket(this.label, this.minutes, this.color);
  final String label;
  final int minutes;
  final Color color;
}

class PlannedActual {
  PlannedActual(this.activity, this.icon, this.planned, this.actual);
  final UserActivity activity;
  final String icon;
  final int planned, actual;
}

class TimeData {
  TimeData({
    required this.period,
    required this.entries,
    required this.running,
    required this.totalMin,
    required this.byArea,
    required this.productiveMin,
    required this.unproductiveMin,
    required this.planned,
    required this.balance,
    required this.areas,
  });

  final Period period;
  final List<TimeEntry> entries;
  final TimeEntry? running;
  final int totalMin, productiveMin, unproductiveMin;
  final List<(String, int, String?)> byArea; // label, minutes, area key (null = other / unproductive)
  final List<PlannedActual> planned;
  final BalanceInfo balance;
  final Map<int, LifeArea> areas;
}

final timeDataProvider = FutureProvider.family<TimeData, Period>((ref, p) async {
  ref.watch(revisionProvider);
  final r = ref.watch(reposProvider);
  final areas = await r.areas.all();
  final byId = {for (final a in areas) a.id: a};
  final t = today();
  final end = p.end.isAfter(t) ? t : p.end;
  final entries = await r.time.entriesForDays(p.start, end);
  final running = await r.time.running();

  var productive = 0, unproductive = 0;
  final perArea = <String, int>{};
  for (final e in entries) {
    final m = e.minutes;
    if (!e.isProductive) {
      unproductive += m;
      perArea['__unproductive'] = (perArea['__unproductive'] ?? 0) + m;
      continue;
    }
    productive += m;
    final k = byId[e.areaId]?.key ?? '__none';
    perArea[k] = (perArea[k] ?? 0) + m;
  }
  final byArea = <(String, int, String?)>[];
  perArea.forEach((k, m) {
    if (k == '__unproductive') {
      byArea.add(('📱 Unproductive', m, '__unproductive'));
    } else if (k == '__none') {
      byArea.add(('Unassigned', m, null));
    } else {
      final a = areas.firstWhere((x) => x.key == k);
      byArea.add(('${a.icon} ${a.name}', m, k));
    }
  });
  byArea.sort((a, b) => b.$2.compareTo(a.$2));

  // Planned vs actual for duration activities with a target.
  final acts = (await r.activities.activities(activeOnly: true)).where((a) => a.inputType == InputType.duration && (a.target ?? 0) > 0);
  final logs = await r.activities.logsBetween(p.start, end);
  final planned = <PlannedActual>[];
  for (final a in acts) {
    final created = dateOnly(a.createdAt);
    final s = created.isAfter(p.start) ? created : p.start;
    if (s.isAfter(end)) continue;
    final days = daysBetween(s, end) + 1;
    final target = a.target!.round();
    final plannedMin = switch (a.frequency) {
      Freq.daily => target * days,
      Freq.weekly =>
        target *
            max(1, a.timesPerPeriod).toInt() *
            max(1, (days / 7).ceil()).toInt(),
      _ => target,
    };
    final actual = logs.where((l) => l.userActivityId == a.id).fold<double>(0, (s, l) => s + l.value).round();
    planned.add(PlannedActual(a, byId[a.areaId]?.icon ?? '⏱️', plannedMin, actual));
  }

  return TimeData(
    period: p,
    entries: entries,
    running: running,
    totalMin: productive + unproductive,
    byArea: byArea,
    productiveMin: productive,
    unproductiveMin: unproductive,
    planned: planned,
    balance: await computeBalance(r, areas),
    areas: byId,
  );
});

class TimeView extends ConsumerWidget {
  const TimeView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(periodProvider('stats'));
    return Column(children: [
      PeriodBar(period: period, onChanged: (p) => ref.read(periodProvider('stats').notifier).state = p),
      asyncView(ref.watch(timeDataProvider(period)), (d) => _body(context, ref, d)),
    ]);
  }

  Widget _body(BuildContext context, WidgetRef ref, TimeData d) {
    final pal = Pal.of(context);
    final p = d.period;
    final top = d.byArea.take(6).toList();
    final restMin = d.byArea.skip(6).fold<int>(0, (s, x) => s + x.$2);
    final segments = [
      for (final b in top)
        DonutSegment(
          b.$1,
          b.$2.toDouble(),
          b.$3 == '__unproductive' ? pal.series[7] : (b.$3 == null ? pal.other : pal.areaColor(b.$3!)),
          valueText: formatMinutes(b.$2),
        ),
      if (restMin > 0) DonutSegment('Other', restMin.toDouble(), pal.other, valueText: formatMinutes(restMin)),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _TimerCard(running: d.running, areas: d.areas),
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Add entry'),
            onPressed: () => showManualTimeEntry(context, ref, day: p.type == PeriodType.day ? p.anchor : today()),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: OutlinedButton.icon(icon: const Text('🍅'), label: const Text('Pomodoro'), onPressed: () => showPomodoro(context, ref))),
      ]),
      const SizedBox(height: 12),
      if (p.type == PeriodType.day)
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CardHeader('Timeline', subtitle: '${formatMinutes(d.totalMin)} logged'),
            TimelineBar(
              segments: [
                for (final e in d.entries)
                  TimelineSegment(
                    e.start.hour + e.start.minute / 60,
                    e.end == null ? DateTime.now().hour + DateTime.now().minute / 60 : (e.end!.day != e.start.day ? 24 : e.end!.hour + e.end!.minute / 60),
                    !e.isProductive ? pal.series[7] : pal.areaColor(d.areas[e.areaId]?.key ?? ''),
                    '${e.label ?? d.areas[e.areaId]?.name ?? 'Entry'}: ${fmtHm(e.start)}–${e.end == null ? 'now' : fmtHm(e.end!)}',
                  ),
              ],
              fromHour: d.entries.isEmpty ? 6 : min(6, d.entries.map((e) => e.start.hour).reduce(min)).toDouble(),
            ),
          ]),
        ),
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardHeader('Time by area', subtitle: p.label),
          if (segments.isEmpty)
            const EmptyHint('No time logged. Start the timer or add an entry.')
          else
            DonutWithLegend(segments: segments, center: formatMinutes(d.totalMin), sub: 'logged'),
        ]),
      ),
      if (d.totalMin > 0)
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const CardHeader('Productive vs unproductive'),
            SplitBar(aLabel: 'Productive', a: d.productiveMin.toDouble(), bLabel: 'Unproductive', b: d.unproductiveMin.toDouble(), bColor: pal.series[7]),
          ]),
        ),
      if (d.planned.isNotEmpty)
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const CardHeader('Planned vs actual'),
            for (final pa in d.planned)
              HBarRow(
                label: '${pa.icon} ${pa.activity.title}',
                valueText: '${formatMinutes(pa.actual)} / ${formatMinutes(pa.planned)}',
                fraction: pa.planned == 0 ? 0 : pa.actual / pa.planned,
                trailing: pa.actual >= pa.planned ? const StatusPill(StatusKind.good, 'Met') : const StatusPill(StatusKind.warning, 'Behind'),
              ),
          ]),
        ),
      BalanceCard(info: d.balance),
      if (p.type == PeriodType.day && d.entries.isNotEmpty)
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const CardHeader('Entries'),
            for (final e in d.entries.reversed)
              Row(children: [
                Text(d.areas[e.areaId]?.icon ?? '⏱️', style: const TextStyle(fontSize: 18)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(e.label ?? d.areas[e.areaId]?.name ?? 'Time entry', style: const TextStyle(fontSize: 14)),
                    Text(
                      '${fmtHm(e.start)}–${e.end == null ? 'running' : fmtHm(e.end!)} · ${formatMinutes(e.minutes)}${e.isProductive ? '' : ' · unproductive'}',
                      style: TextStyle(fontSize: 12, color: pal.muted),
                    ),
                  ]),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 18),
                  onPressed: () async {
                    await ref.read(reposProvider).time.delete(e.id!);
                    await afterChange(ref);
                  },
                ),
              ]),
          ]),
        ),
    ]);
  }
}

class _TimerCard extends ConsumerStatefulWidget {
  const _TimerCard({required this.running, required this.areas});
  final TimeEntry? running;
  final Map<int, LifeArea> areas;

  @override
  ConsumerState<_TimerCard> createState() => _TimerCardState();
}

class _TimerCardState extends ConsumerState<_TimerCard> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (widget.running != null && mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  String _elapsed(DateTime start) {
    final d = DateTime.now().difference(start);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    final run = widget.running;
    return AppCard(
      color: pal.accentSoft,
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              run == null ? '⏱️ Timer' : '⏱️ Running · ${widget.areas[run.areaId]?.icon ?? ''} ${run.label ?? widget.areas[run.areaId]?.name ?? ''}',
              style: TextStyle(fontSize: 12, color: pal.text2),
              overflow: TextOverflow.ellipsis,
            ),
            Text(run == null ? '00:00:00' : _elapsed(run.start),
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
          ]),
        ),
        if (run == null)
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Start'),
            onPressed: () => _start(context),
          )
        else
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44), backgroundColor: Pal.critical),
            icon: const Icon(Icons.stop),
            label: const Text('Stop'),
            onPressed: () async {
              await ref.read(reposProvider).time.stop(run);
              await afterChange(ref);
              if (context.mounted) showSnack(context, 'Logged ${formatMinutes(DateTime.now().difference(run.start).inMinutes)}');
            },
          ),
      ]),
    );
  }

  Future<void> _start(BuildContext context) async {
    final res = await showDialog<_EntryDraft>(context: context, builder: (_) => const _EntryDialog(title: 'Start timer', withTimes: false));
    if (res == null) return;
    await ref.read(reposProvider).time.start(areaId: res.areaId, label: res.label, productive: res.productive);
    await afterChange(ref);
  }
}

class _EntryDraft {
  _EntryDraft(this.areaId, this.label, this.productive, this.start, this.end);
  final int? areaId;
  final String? label;
  final bool productive;
  final TimeOfDay? start, end;
}

class _EntryDialog extends ConsumerStatefulWidget {
  const _EntryDialog({required this.title, required this.withTimes});
  final String title;
  final bool withTimes;

  @override
  ConsumerState<_EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends ConsumerState<_EntryDialog> {
  int? _areaId;
  final _label = TextEditingController();
  bool _productive = true;
  TimeOfDay _start = TimeOfDay(hour: max(0, DateTime.now().hour - 1), minute: 0);
  TimeOfDay _end = TimeOfDay(hour: DateTime.now().hour, minute: 0);

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final areas = ref.watch(areasProvider).valueOrNull ?? const <LifeArea>[];
    _areaId ??= areas.where((a) => a.key == 'career').map((a) => a.id).firstOrNull;
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (areas.isNotEmpty)
            LabeledDropdown<int>(
              label: 'Life area',
              value: _areaId ?? areas.first.id,
              items: {for (final a in areas) a.id: '${a.icon} ${a.name}'},
              onChanged: (v) => setState(() => _areaId = v),
            ),
          TextField(controller: _label, decoration: const InputDecoration(labelText: 'What are you doing? (optional)')),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Productive time'),
            subtitle: const Text('Turn off for e.g. social media scrolling'),
            value: _productive,
            onChanged: (v) => setState(() => _productive = v),
          ),
          if (widget.withTimes)
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    final t = await showTimePicker(context: context, initialTime: _start);
                    if (t != null) setState(() => _start = t);
                  },
                  child: Text('From ${fmtHmParts(_start.hour, _start.minute)}'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    final t = await showTimePicker(context: context, initialTime: _end);
                    if (t != null) setState(() => _end = t);
                  },
                  child: Text('To ${fmtHmParts(_end.hour, _end.minute)}'),
                ),
              ),
            ]),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Navigator.pop(
            context,
            _EntryDraft(_areaId ?? (areas.isEmpty ? null : areas.first.id), _label.text.trim().isEmpty ? null : _label.text.trim(), _productive, _start, _end),
          ),
          child: Text(widget.withTimes ? 'Save' : 'Start'),
        ),
      ],
    );
  }
}

/// Adds a time entry with explicit start / end on [day].
Future<void> showManualTimeEntry(BuildContext context, WidgetRef ref, {required DateTime day}) async {
  final res = await showDialog<_EntryDraft>(context: context, builder: (_) => const _EntryDialog(title: 'Add time entry', withTimes: true));
  if (res == null || res.start == null || res.end == null) return;
  final start = DateTime(day.year, day.month, day.day, res.start!.hour, res.start!.minute);
  var end = DateTime(day.year, day.month, day.day, res.end!.hour, res.end!.minute);
  if (!end.isAfter(start)) end = end.add(const Duration(days: 1));
  await ref.read(reposProvider).time.add(TimeEntry(
        areaId: res.areaId,
        label: res.label,
        isProductive: res.productive,
        source: TimeSource.manual,
        start: start,
        end: end,
      ));
  await afterChange(ref);
  if (context.mounted) showSnack(context, 'Added ${formatMinutes(end.difference(start).inMinutes)}');
}

/// 25-minute focus timer. Completed sessions are logged as time and count toward a Pomodoro activity.
Future<void> showPomodoro(BuildContext context, WidgetRef ref) =>
    showDialog<void>(context: context, barrierDismissible: false, builder: (_) => const _PomodoroDialog());

class _PomodoroDialog extends ConsumerStatefulWidget {
  const _PomodoroDialog();

  @override
  ConsumerState<_PomodoroDialog> createState() => _PomodoroDialogState();
}

class _PomodoroDialogState extends ConsumerState<_PomodoroDialog> {
  static const _length = Duration(minutes: 25);
  Timer? _timer;
  DateTime? _startedAt;
  Duration _left = _length;
  bool _done = false;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _start() {
    _startedAt = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) async {
      final left = _length - DateTime.now().difference(_startedAt!);
      if (left <= Duration.zero) {
        _timer?.cancel();
        if (!mounted) return;
        setState(() {
          _left = Duration.zero;
          _done = true;
        });
        await _log();
      } else if (mounted) {
        setState(() => _left = left);
      }
    });
    setState(() {});
  }

  Future<void> _log() async {
    final r = ref.read(reposProvider);
    final areas = await r.areas.all();
    final timeArea = areas.where((a) => a.key == 'career').map((a) => a.id).firstOrNull;
    final end = DateTime.now();
    await r.time.add(TimeEntry(areaId: timeArea, label: '🍅 Pomodoro', source: TimeSource.pomodoro, start: end.subtract(_length), end: end));
    final acts = await r.activities.activities(activeOnly: true);
    final pomo = acts.where((a) => a.title.toLowerCase().contains('pomodoro')).firstOrNull;
    if (pomo != null) {
      final logs = await r.activities.logsBetween(today(), today());
      final current = logs.where((l) => l.userActivityId == pomo.id).map((l) => l.value).firstOrNull ?? 0;
      await r.activities.setLog(pomo, today(), current + 1);
    }
    if (mounted) await afterChange(ref);
  }

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    final m = _left.inMinutes.toString().padLeft(2, '0');
    final s = (_left.inSeconds % 60).toString().padLeft(2, '0');
    final running = _timer?.isActive ?? false;
    return AlertDialog(
      title: const Text('🍅 Pomodoro'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        RingChart(fraction: 1 - _left.inSeconds / _length.inSeconds, size: 160, stroke: 12, center: '$m:$s'),
        const SizedBox(height: 12),
        Text(
          _done ? 'Session complete! Logged 25 minutes. Take a 5-minute break.' : 'Focus on one task for 25 minutes.',
          textAlign: TextAlign.center,
          style: TextStyle(color: pal.text2),
        ),
      ]),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(_done || !running ? 'Close' : 'Cancel session'),
        ),
        if (!running && !_done) FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 40)), onPressed: _start, child: const Text('Start')),
      ],
    );
  }
}
