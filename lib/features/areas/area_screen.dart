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
import '../activities/activity_editor.dart';
import '../activities/activity_row.dart';
import '../goals/goals_view.dart';
import '../journal/journal_screen.dart';
import '../learning/books_card.dart';
import '../priorities/priorities_screen.dart';
import '../relationships/contacts_card.dart';
import '../time/time_view.dart';

class MetricSeries {
  MetricSeries(this.activity, this.values, this.labels, this.summary);
  final UserActivity activity;
  final List<double?> values;
  final List<String> labels;
  final String summary;
}

class AreaData {
  AreaData({
    required this.area,
    required this.score,
    required this.prevScore,
    required this.completion,
    required this.rows,
    required this.heat,
    required this.monthBars,
    required this.metrics,
    required this.mood,
    required this.notes,
    required this.balance,
  });

  final LifeArea area;
  final double? score, prevScore, completion;
  final List<ActivityRowData> rows;
  final List<double?> heat;
  final List<double> monthBars;
  final List<MetricSeries> metrics;
  final List<double?>? mood;
  final List<JournalEntry> notes;
  final BalanceInfo? balance;
}

final areaDataProvider = FutureProvider.family<AreaData, (int, Period)>((ref, key) async {
  ref.watch(revisionProvider);
  final (areaId, p) = key;
  final r = ref.watch(reposProvider);
  final weekStart = ref.watch(weekStartProvider);
  final areas = await r.areas.all();
  final area = areas.firstWhere((a) => a.id == areaId);
  final acts = (await r.activities.activities(activeOnly: true)).where((a) => a.areaId == areaId).toList();
  final t = today();
  final (from, to) = scoreRangeFor(p, weekStart);
  final (pFrom, pTo) = previousRange(p, weekStart);
  final logStart = [p.start, addDays(t, -400), pFrom].reduce((a, b) => a.isBefore(b) ? a : b);
  final logEnd = p.end.isAfter(t) ? p.end : t;
  final logs = LogIndex(await r.activities.logsBetween(logStart, logEnd));
  final ratings = await r.reviews.ratingsBetween(weekStartOf(pFrom, startWeekday: weekStart), to);
  ScoreResult score(DateTime a, DateTime b) => computeScores(
        areas: [area],
        activities: acts,
        logs: logs,
        ratings: ratings.where((x) => x.areaId == areaId && !parseYmd(x.weekStart).isBefore(weekStartOf(a, startWeekday: weekStart)) && !parseYmd(x.weekStart).isAfter(b)).toList(),
        from: a,
        to: b,
        todayDate: t,
        weekStartDay: weekStart,
      );
  final now = score(from, to);
  final before = score(pFrom, pTo);

  final date = p.type == PeriodType.day ? p.anchor : logDateForPeriod(p);
  final rows = [
    for (final a in acts.where((a) => p.type != PeriodType.day || !dateOnly(a.createdAt).isAfter(date)))
      buildRowData(a, area.icon, logs, date, weekStart: weekStart),
  ];

  final heat = <double?>[];
  final monthBars = <double>[];
  final metrics = <MetricSeries>[];
  List<double?>? mood;
  if (p.type != PeriodType.day) {
    for (var d = p.start; !d.isAfter(p.end); d = addDays(d, 1)) {
      heat.add(d.isAfter(t) ? null : dayCompletion(acts, logs, d));
    }
    if (p.type == PeriodType.year) {
      for (var m = 1; m <= 12; m++) {
        final ms = DateTime(p.anchor.year, m, 1);
        final c = ms.isAfter(t) ? null : averageCompletion(acts, logs, ms, DateTime(p.anchor.year, m + 1, 0), weekStart: weekStart);
        monthBars.add(((c ?? 0) * 100).roundToDouble());
      }
    }
    for (final a in acts.where((a) => a.inputType != InputType.checkbox && a.inputType != InputType.text)) {
      final values = <double?>[];
      final labels = <String>[];
      if (p.type == PeriodType.month) {
        for (var d = p.start; !d.isAfter(p.end); d = addDays(d, 1)) {
          values.add(logs.value(a.id!, d));
          labels.add(fmtMonthDay(d));
        }
      } else {
        for (var m = 1; m <= 12; m++) {
          final ms = DateTime(p.anchor.year, m, 1), me = DateTime(p.anchor.year, m + 1, 0);
          final agg = a.aggType == Agg.last ? logs.lastIn(a, ms, me) : aggregate(a.aggType, logs.valuesIn(a, ms, me));
          values.add(agg);
          labels.add(monthShort[m - 1]);
        }
      }
      final all = logs.valuesIn(a, p.start, p.end);
      final total = a.aggType == Agg.last ? logs.lastIn(a, p.start, p.end) : aggregate(a.aggType, all);
      if (all.isEmpty) continue;
      final aggWord = switch (a.aggType) { Agg.avg => 'avg', Agg.sum => 'total', Agg.last => 'latest', _ => 'days' };
      metrics.add(MetricSeries(a, values, labels, total == null ? '' : '$aggWord ${formatValue(total, a.aggType == Agg.count ? 'days' : a.unit)}'));
    }
    if (area.key == 'mind') {
      final cis = await r.checkIns.between(p.start, p.end);
      final byDate = {for (final c in cis) c.date: c.mood};
      if (p.type == PeriodType.month) {
        mood = [
          for (var d = p.start; !d.isAfter(p.end); d = addDays(d, 1))
            byDate[ymd(d)]?.toDouble(),
        ];
      } else {
        mood = [
          for (var m = 1; m <= 12; m++)
            () {
              final vals = cis.where((c) => c.mood != null && parseYmd(c.date).month == m).map((c) => c.mood!.toDouble()).toList();
              return vals.isEmpty ? null : vals.reduce((a, b) => a + b) / vals.length;
            }(),
        ];
      }
    }
  }

  final notes = await r.journal.list(areaId: areaId, limit: 3);
  final balance = (area.key == 'rest' || area.key == 'time' || area.key == 'career') ? await computeBalance(r, areas) : null;

  return AreaData(
    area: area,
    score: now.areaScores[areaId],
    prevScore: before.areaScores[areaId],
    completion: now.areaCompletion[areaId],
    rows: rows,
    heat: heat,
    monthBars: monthBars,
    metrics: metrics,
    mood: mood,
    notes: notes,
    balance: balance,
  );
});

class AreaScreen extends ConsumerWidget {
  const AreaScreen({super.key, required this.areaId});
  final int areaId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = 'area_$areaId';
    final period = ref.watch(periodProvider(key));
    final area = (ref.watch(areasProvider).valueOrNull ?? const <LifeArea>[]).where((a) => a.id == areaId).firstOrNull;
    return Scaffold(
      appBar: AppBar(
        title: Text(area == null ? 'Area' : '${area.icon} ${area.name}', overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Add activity',
            icon: const Icon(Icons.add),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AddActivityScreen(initialAreaId: areaId))),
          ),
        ],
      ),
      body: ListView(
        padding: pagePadding,
        children: [
          PeriodBar(period: period, onChanged: (p) => ref.read(periodProvider(key).notifier).state = p),
          asyncView(ref.watch(areaDataProvider((areaId, period))), (d) => _AreaBody(data: d, period: period)),
        ],
      ),
    );
  }
}

class _AreaBody extends ConsumerWidget {
  const _AreaBody({required this.data, required this.period});
  final AreaData data;
  final Period period;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pal = Pal.of(context);
    final d = data;
    final p = period;
    final t = today();
    final daily = d.rows.where((r) => r.activity.isDailyLike).toList();
    final periodic = d.rows.where((r) => !r.activity.isDailyLike).toList();
    final key = d.area.key;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      AppCard(
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Area score · ${p.type == PeriodType.day ? 'this week' : 'this ${p.noun}'}', style: TextStyle(fontSize: 12, color: pal.text2)),
              Text(d.score == null ? '–' : '${d.score!.toStringAsFixed(1)} / 10', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700)),
              if (d.score != null && d.prevScore != null)
                DeltaText(((d.score! - d.prevScore!) * 10).round() / 10, suffix: ' vs previous', format: (v) => v.toStringAsFixed(1)),
            ]),
          ),
          if (d.completion != null) RingChart(fraction: d.completion!, size: 64),
        ]),
      ),
      if (p.type == PeriodType.day) ...[
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const CardHeader('Daily & weekly'),
            if (daily.isEmpty) const EmptyHint('No daily activities in this area yet.') else for (final r in daily) ActivityRow(r),
          ]),
        ),
        if (periodic.isNotEmpty)
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const CardHeader('Monthly & yearly'),
              for (final r in periodic) ActivityRow(r),
            ]),
          ),
      ] else ...[
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const CardHeader('Consistency', subtitle: 'daily activities'),
            if (p.type == PeriodType.month)
              MonthHeatmap(
                year: p.anchor.year,
                month: p.anchor.month,
                values: d.heat,
                todayIndex: p.contains(t) ? t.day - 1 : null,
                tipFor: (i) => d.heat[i] == null ? 'Nothing due' : '${fmtMonthDay(addDays(p.start, i))}: ${formatPct(d.heat[i]!)} done',
              )
            else
              YearHeatmap(
                year: p.anchor.year,
                values: d.heat,
                tipFor: (i) => '${fmtMonthDay(addDays(p.start, i))}: ${formatPct(d.heat[i] ?? 0)} done',
              ),
          ]),
        ),
        if (p.type == PeriodType.year)
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const CardHeader('Completion by month'),
              BarChart(values: d.monthBars, labels: monthShort, maxValue: 100, format: (v) => '${v.round()}%', shortLabel: (l) => l[0]),
            ]),
          ),
        if (d.mood != null && d.mood!.any((v) => v != null))
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const CardHeader('Mood', subtitle: 'from daily check-ins (1–5)'),
              LineChart(
                values: d.mood!,
                labels: p.type == PeriodType.month ? [for (var i = 0; i < d.mood!.length; i++) fmtMonthDay(addDays(p.start, i))] : monthShort,
                minValue: 1,
                maxValue: 5,
                labelEvery: p.type == PeriodType.month ? 7 : 2,
              ),
            ]),
          ),
        for (final m in d.metrics)
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CardHeader(m.activity.title, subtitle: m.summary),
              if (m.activity.aggType == Agg.sum || m.activity.aggType == Agg.count)
                BarChart(
                  values: [for (final v in m.values) v ?? 0],
                  labels: m.labels,
                  labelEvery: p.type == PeriodType.month ? 5 : 1,
                  shortLabel: p.type == PeriodType.month ? ((String l) => l.split(' ').last) : ((String l) => l[0]),
                  format: (v) => formatValue(v, m.activity.unit),
                )
              else
                LineChart(
                  values: m.values,
                  labels: m.labels,
                  labelEvery: p.type == PeriodType.month ? 7 : 2,
                  format: (v) => formatNum(v),
                ),
            ]),
          ),
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CardHeader(p.type == PeriodType.year ? 'This year' : 'This month', subtitle: 'all activities'),
            if (d.rows.isEmpty) const EmptyHint('No activities in this area yet.') else for (final r in d.rows) ActivityRow(r),
          ]),
        ),
      ],
      // Area-specific widgets.
      if (key == 'relationships') const ContactsCard(),
      if (key == 'learning') const BooksCard(),
      if (key == 'finance')
        AppCard(
          onTap: () {
            ref.read(tabIndexProvider.notifier).state = 3;
            Navigator.of(context).popUntil((r) => r.isFirst);
          },
          child: const Row(children: [
            Text('💰', style: TextStyle(fontSize: 22)),
            SizedBox(width: 10),
            Expanded(child: Text('Open the Money dashboard for spending, budgets and investments')),
            Icon(Icons.chevron_right),
          ]),
        ),
      if (key == 'time')
        AppCard(
          child: Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.grid_view),
                label: const Text('Priorities'),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PrioritiesScreen())),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Text('🍅'),
                label: const Text('Pomodoro'),
                onPressed: () => showPomodoro(context, ref),
              ),
            ),
          ]),
        ),
      if (d.balance != null) BalanceCard(info: d.balance!),
      const SectionLabel('Goals in this area'),
      GoalsView(areaId: d.area.id),
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardHeader(
            'Journal notes',
            trailing: TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => JournalScreen(initialAreaId: d.area.id))),
              child: const Text('Write'),
            ),
          ),
          if (d.notes.isEmpty)
            const EmptyHint('No notes tagged with this area yet.')
          else
            for (final n in d.notes)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('“${n.text}”  · ${fmtMonthDay(parseYmd(n.date))}', style: TextStyle(fontSize: 13, color: pal.text2), maxLines: 3, overflow: TextOverflow.ellipsis),
              ),
        ]),
      ),
    ]);
  }
}
