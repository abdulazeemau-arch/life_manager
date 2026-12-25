import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../domain/dates.dart';
import '../../domain/scoring.dart';
import '../../shared/charts.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/loaders.dart';
import '../../state/providers.dart';
import '../areas/area_screen.dart';
import '../goals/goals_view.dart';
import 'activity_editor.dart';
import 'activity_row.dart';

class ActivityTab extends ConsumerWidget {
  const ActivityTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seg = ref.watch(activitySegProvider);
    return ListView(
      padding: pagePadding,
      children: [
        Row(children: [
          const Expanded(child: Text('Activity', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700))),
          IconButton.filledTonal(
            tooltip: seg == 'goals' ? 'New goal' : 'Add activity',
            icon: const Icon(Icons.add),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => seg == 'goals' ? const GoalEditorScreen() : const AddActivityScreen(),
            )),
          ),
        ]),
        const SizedBox(height: 8),
        SegmentTabs(
          options: const {'activities': 'Activities', 'areas': 'Areas', 'goals': 'Goals'},
          selected: seg,
          onChanged: (v) => ref.read(activitySegProvider.notifier).state = v,
        ),
        switch (seg) {
          'areas' => const AreasGrid(),
          'goals' => const GoalsView(),
          _ => const ActivitiesView(),
        },
      ],
    );
  }
}

class ActivitiesData {
  ActivitiesData({
    required this.period,
    required this.dayRows,
    required this.dueSoon,
    required this.doneCount,
    required this.dueCount,
    required this.avgCompletion,
    required this.prevCompletion,
    required this.dayValues,
    required this.areaCompletion,
    required this.periodicRows,
    required this.mostSkipped,
    required this.monthCompletion,
    required this.bestStreak,
    required this.bestStreakTitle,
    required this.areas,
    required this.hasActivities,
  });

  final Period period;
  final List<ActivityRowData> dayRows, dueSoon, periodicRows;
  final int doneCount, dueCount;
  final double? avgCompletion, prevCompletion;
  final List<double?> dayValues;
  final Map<LifeArea, double> areaCompletion;
  final List<(UserActivity, int)> mostSkipped;
  final List<double> monthCompletion;
  final int bestStreak;
  final String bestStreakTitle;
  final Map<int, LifeArea> areas;
  final bool hasActivities;
}

final activitiesDataProvider = FutureProvider.family<ActivitiesData, Period>((ref, p) async {
  ref.watch(revisionProvider);
  final r = ref.watch(reposProvider);
  final weekStart = ref.watch(weekStartProvider);
  final areas = await r.areas.all();
  final byId = {for (final a in areas) a.id: a};
  final acts = (await r.activities.activities(activeOnly: true)).toList();
  final t = today();
  final from = p.start.isBefore(addDays(t, -400)) ? p.start : addDays(t, -400);
  final prev = p.shift(-1);
  final logsFrom = prev.start.isBefore(from) ? prev.start : from;
  final to = p.end.isAfter(t) ? p.end : t;
  final logs = LogIndex(await r.activities.logsBetween(logsFrom, to));
  String icon(UserActivity a) => byId[a.areaId]?.icon ?? '•';

  final date = p.type == PeriodType.day ? p.anchor : logDateForPeriod(p);
  final dayRows = <ActivityRowData>[];
  final dueSoon = <ActivityRowData>[];
  var done = 0, due = 0;
  if (p.type == PeriodType.day) {
    for (final a in acts.where((a) => a.isDailyLike && !dateOnly(a.createdAt).isAfter(date))) {
      final row = buildRowData(a, icon(a), logs, date, weekStart: weekStart);
      dayRows.add(row);
      if (a.frequency == Freq.daily) {
        due++;
        if (row.done) done++;
      }
    }
    for (final a in acts.where((a) => !a.isDailyLike)) {
      final row = buildRowData(a, icon(a), logs, date, weekStart: weekStart);
      final dueDate = dueDateOf(a, date)!;
      if (!row.done && daysBetween(date, dueDate) <= 7) dueSoon.add(row);
    }
  }

  final dayValues = <double?>[];
  if (p.type != PeriodType.day) {
    for (var d = p.start; !d.isAfter(p.end); d = addDays(d, 1)) {
      dayValues.add(d.isAfter(t) ? null : dayCompletion(acts, logs, d));
    }
  }

  final areaCompletion = <LifeArea, double>{};
  for (final area in areas) {
    final areaActs = acts.where((a) => a.areaId == area.id).toList();
    if (areaActs.isEmpty) continue;
    final c = averageCompletion(areaActs, logs, p.start, p.end, weekStart: weekStart);
    if (c != null) areaCompletion[area] = c;
  }

  final periodicFreq = p.type == PeriodType.year ? Freq.yearly : Freq.monthly;
  final periodicRows = p.type == PeriodType.day
      ? <ActivityRowData>[]
      : [for (final a in acts.where((a) => a.frequency == periodicFreq)) buildRowData(a, icon(a), logs, date, weekStart: weekStart)];

  final skipped = <(UserActivity, int)>[];
  if (p.type != PeriodType.day) {
    for (final a in acts.where((a) => a.frequency == Freq.daily)) {
      final c = activityCompletion(a, logs, p.start, p.end, t, weekStartDay: weekStart);
      if (c != null && c.due - c.score >= 3) skipped.add((a, (c.due - c.score).round()));
    }
    skipped.sort((x, y) => y.$2.compareTo(x.$2));
  }

  final monthCompletion = <double>[];
  if (p.type == PeriodType.year) {
    for (var m = 1; m <= 12; m++) {
      final ms = DateTime(p.anchor.year, m, 1);
      final c = ms.isAfter(t) ? null : averageCompletion(acts, logs, ms, DateTime(p.anchor.year, m + 1, 0), weekStart: weekStart);
      monthCompletion.add(((c ?? 0) * 100).roundToDouble());
    }
  }

  var best = 0;
  var bestTitle = '';
  for (final a in acts) {
    final s = streak(a, logs, t, weekStartDay: weekStart);
    if (s > best) {
      best = s;
      bestTitle = a.title;
    }
  }

  return ActivitiesData(
    period: p,
    dayRows: dayRows,
    dueSoon: dueSoon,
    doneCount: done,
    dueCount: due,
    avgCompletion: p.type == PeriodType.day ? null : averageCompletion(acts, logs, p.start, p.end, weekStart: weekStart),
    prevCompletion: p.type == PeriodType.day ? null : averageCompletion(acts, logs, prev.start, prev.end, weekStart: weekStart),
    dayValues: dayValues,
    areaCompletion: areaCompletion,
    periodicRows: periodicRows,
    mostSkipped: skipped.take(3).toList(),
    monthCompletion: monthCompletion,
    bestStreak: best,
    bestStreakTitle: bestTitle,
    areas: byId,
    hasActivities: acts.isNotEmpty,
  );
});

class ActivitiesView extends ConsumerWidget {
  const ActivitiesView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(periodProvider('activity'));
    return Column(children: [
      PeriodBar(period: period, onChanged: (p) => ref.read(periodProvider('activity').notifier).state = p),
      asyncView(ref.watch(activitiesDataProvider(period)), (d) => _body(context, ref, d)),
    ]);
  }

  Widget _body(BuildContext context, WidgetRef ref, ActivitiesData d) {
    final pal = Pal.of(context);
    if (!d.hasActivities) {
      return AppCard(
        child: EmptyHint(
          "You're not following any activities yet. Pick a few suggestions to start growing every day.",
          actionLabel: 'Add activities',
          onAction: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AddActivityScreen())),
        ),
      );
    }
    final p = d.period;
    if (p.type == PeriodType.day) {
      final pct = d.dueCount == 0 ? 0.0 : d.doneCount / d.dueCount;
      final groups = <int, List<ActivityRowData>>{};
      for (final r in d.dayRows) {
        groups.putIfAbsent(r.activity.areaId, () => []).add(r);
      }
      final topStreaks = [...d.dayRows]..sort((a, b) => b.streak.compareTo(a.streak));
      return Column(children: [
        AppCard(
          child: Row(children: [
            RingChart(fraction: pct),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${d.doneCount} of ${d.dueCount} daily done', style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(d.dueCount - d.doneCount == 0 ? 'All done. Great day! 🎉' : '${d.dueCount - d.doneCount} left · keep going!',
                    style: TextStyle(fontSize: 12, color: pal.text2)),
                if (topStreaks.isNotEmpty && topStreaks.first.streak > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      topStreaks.where((r) => r.streak > 0).take(3).map((r) => '🔥 ${r.activity.title.split(' ').first} ${r.streak}').join(' · '),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
              ]),
            ),
          ]),
        ),
        if (d.dueSoon.isNotEmpty)
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const CardHeader('Due soon', subtitle: 'monthly & yearly'),
              for (final r in d.dueSoon) ActivityRow(r),
            ]),
          ),
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final e in groups.entries) ...[
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('${d.areas[e.key]?.icon ?? ''} ${d.areas[e.key]?.name ?? ''}',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: pal.text2)),
              ),
              for (final r in e.value) ActivityRow(r),
            ],
            if (groups.isEmpty) const EmptyHint('No daily or weekly activities. Add some from the + button.'),
          ]),
        ),
      ]);
    }

    final isYear = p.type == PeriodType.year;
    final t = today();
    final avg = d.avgCompletion;
    final doneCount = d.periodicRows.where((r) => r.done).length;
    return Column(children: [
      AppCard(
        child: Row(children: [
          RingChart(fraction: avg ?? 0, center: avg == null ? '–' : formatPct(avg)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(avg == null ? 'No data yet' : '${formatPct(avg)} avg completion', style: const TextStyle(fontWeight: FontWeight.w700)),
              if (avg != null && d.prevCompletion != null)
                DeltaText(((avg - d.prevCompletion!) * 100).round(), suffix: ' pts vs last ${p.noun}'),
              if (d.bestStreak > 0) Text('Longest current streak: ${d.bestStreak} · ${d.bestStreakTitle}', style: TextStyle(fontSize: 12, color: pal.text2)),
            ]),
          ),
        ]),
      ),
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardHeader(isYear ? '${p.anchor.year} daily completion' : 'Daily completion', subtitle: 'tap a day'),
          if (isYear)
            YearHeatmap(
              year: p.anchor.year,
              values: d.dayValues,
              tipFor: (i) => '${fmtMonthDay(addDays(p.start, i))}: ${formatPct(d.dayValues[i] ?? 0)} done',
            )
          else
            MonthHeatmap(
              year: p.anchor.year,
              month: p.anchor.month,
              values: d.dayValues,
              todayIndex: p.contains(t) ? t.day - 1 : null,
              tipFor: (i) => d.dayValues[i] == null ? 'No daily activities due' : '${fmtMonthDay(addDays(p.start, i))}: ${formatPct(d.dayValues[i]!)} done',
            ),
        ]),
      ),
      if (isYear)
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const CardHeader('Completion by month'),
            BarChart(values: d.monthCompletion, labels: monthShort, maxValue: 100, format: (v) => '${v.round()}%', shortLabel: (l) => l[0]),
          ]),
        ),
      if (d.areaCompletion.isNotEmpty)
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const CardHeader('By life area'),
            for (final e in d.areaCompletion.entries)
              HBarRow(
                label: '${e.key.icon} ${e.key.name}',
                valueText: formatPct(e.value),
                fraction: e.value,
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AreaScreen(areaId: e.key.id))),
              ),
          ]),
        ),
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardHeader(isYear ? 'Yearly activities' : 'Monthly activities', subtitle: '$doneCount of ${d.periodicRows.length} done'),
          if (d.periodicRows.isEmpty)
            EmptyHint('No ${isYear ? 'yearly' : 'monthly'} activities yet.')
          else
            for (final r in d.periodicRows) ActivityRow(r),
        ]),
      ),
      if (d.mostSkipped.isNotEmpty)
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const CardHeader('Most skipped'),
            Text(
              d.mostSkipped.map((s) => '${d.areas[s.$1.areaId]?.icon ?? ''} ${s.$1.title} (${s.$2} misses)').join('\n'),
              style: TextStyle(fontSize: 13, color: pal.text2, height: 1.6),
            ),
          ]),
        ),
    ]);
  }
}

/// Grid of all life areas with this month's score.
final areaScoresProvider = FutureProvider<Map<int, double?>>((ref) async {
  ref.watch(revisionProvider);
  final r = ref.watch(reposProvider);
  final weekStart = ref.watch(weekStartProvider);
  final t = today();
  final res = await loadScores(
    r,
    areas: await r.areas.all(),
    activities: await r.activities.activities(activeOnly: true),
    from: DateTime(t.year, t.month, 1),
    to: t,
    weekStart: weekStart,
  );
  return res.areaScores;
});

class AreasGrid extends ConsumerWidget {
  const AreasGrid({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pal = Pal.of(context);
    final areas = ref.watch(areasProvider).valueOrNull ?? const <LifeArea>[];
    final scores = ref.watch(areaScoresProvider).valueOrNull ?? const <int, double?>{};
    final sorted = [...areas]..sort((a, b) => (a.isFocus == b.isFocus) ? a.sortOrder.compareTo(b.sortOrder) : (a.isFocus ? -1 : 1));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Tap an area for its Day / Month / Year view. Scores are for this month.', style: TextStyle(fontSize: 12, color: pal.text2)),
      const SizedBox(height: 10),
      TileGrid(children: [
        for (final a in sorted)
          Opacity(
            opacity: a.isFocus ? 1 : 0.55,
            child: AppCard(
              margin: EdgeInsets.zero,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AreaScreen(areaId: a.id))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(a.icon, style: const TextStyle(fontSize: 24)),
                const SizedBox(height: 6),
                SizedBox(
                  height: 36,
                  child: Text(a.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600), maxLines: 2, overflow: TextOverflow.ellipsis),
                ),
                Text(
                  scores[a.id] == null ? (a.isFocus ? 'No data yet' : 'Hidden') : 'Score ${scores[a.id]!.toStringAsFixed(1)} / 10',
                  style: TextStyle(fontSize: 12, color: pal.text2),
                ),
                const SizedBox(height: 6),
                ProgressBar(min(1.0, (scores[a.id] ?? 0) / 10), height: 6),
              ]),
            ),
          ),
      ]),
    ]);
  }
}
