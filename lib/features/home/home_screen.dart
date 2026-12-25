import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../domain/dates.dart';
import '../../domain/insights.dart';
import '../../domain/scoring.dart';
import '../../shared/charts.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/loaders.dart';
import '../../state/providers.dart';
import '../activities/activity_editor.dart';
import '../areas/area_screen.dart';
import '../checkin/checkin_screen.dart';
import '../journal/journal_screen.dart';
import '../priorities/priorities_screen.dart';
import '../settings/settings_screen.dart';
import '../weekly_review/weekly_review_screen.dart';

class HomeData {
  HomeData({
    required this.period,
    required this.profile,
    required this.focusAreas,
    required this.scores,
    required this.lifeScore,
    required this.prevLifeScore,
    required this.doneToday,
    required this.dueToday,
    required this.periodCompletion,
    required this.spentCents,
    required this.budgetCents,
    required this.investedCents,
    required this.portfolioCents,
    required this.timeMin,
    required this.priorities,
    required this.checkIn,
    required this.streaks,
    required this.nudge,
    required this.mood,
    required this.lifeTrend,
    required this.yearStats,
    required this.hasActivities,
  });

  final Period period;
  final Profile profile;
  final List<LifeArea> focusAreas;
  final Map<int, double?> scores;
  final int? lifeScore, prevLifeScore;
  final int doneToday, dueToday;
  final double? periodCompletion;
  final int spentCents, budgetCents, investedCents, portfolioCents, timeMin;
  final List<DailyPriority> priorities;
  final CheckIn? checkIn;
  final List<(UserActivity, int)> streaks;
  final Insight? nudge;
  final List<double?> mood;
  final List<double?> lifeTrend;
  final List<(String, String, String)> yearStats;
  final bool hasActivities;
}

final homeDataProvider = FutureProvider.family<HomeData, Period>((ref, p) async {
  ref.watch(revisionProvider);
  final r = ref.watch(reposProvider);
  final weekStart = ref.watch(weekStartProvider);
  final currency = ref.watch(currencyProvider);
  final profile = (await r.profile.get())!;
  final areas = await r.areas.all();
  final focus = areas.where((a) => a.isFocus).toList();
  final acts = await r.activities.activities(activeOnly: true);
  final t = today();

  final (from, to) = scoreRangeFor(p, weekStart);
  final (pf, pt) = previousRange(p, weekStart);
  final now = await loadScores(r, areas: areas, activities: acts, from: from, to: to, weekStart: weekStart);
  final prev = await loadScores(r, areas: areas, activities: acts, from: pf, to: pt, weekStart: weekStart);

  final end = p.end.isAfter(t) ? t : p.end;
  final logs = LogIndex(await r.activities.logsBetween(p.start.isBefore(addDays(t, -400)) ? p.start : addDays(t, -400), end.isAfter(t) ? end : t));
  final dailyDue = acts.where((a) => a.frequency == Freq.daily && !dateOnly(a.createdAt).isAfter(p.anchor)).toList();
  final doneToday = dailyDue.where((a) => logs.doneOn(a, p.anchor)).length;

  final txns = await r.money.txnsBetween(p.start, end);
  final spent = txns.where((x) => x.type == TxnType.expense).fold<int>(0, (s, x) => s + x.amountCents);
  final invested = (await r.investments.txnsBetween(p.start, end)).where((x) => x.type == 'buy').fold<int>(0, (s, x) => s + x.amountCents);
  final timeMin = (await r.time.entriesForDays(p.start, end)).fold<int>(0, (s, e) => s + e.minutes);

  final streaks = <(UserActivity, int)>[
    for (final a in acts.where((a) => a.frequency == Freq.daily)) (a, streak(a, logs, t, weekStartDay: weekStart)),
  ].where((x) => x.$2 > 0).toList()
    ..sort((a, b) => b.$2.compareTo(a.$2));

  Insight? nudge;
  if (p.type == PeriodType.day) {
    try {
      final ins = await buildInsights(r, currency: currency);
      nudge = ins.where((i) => i.isNudge).firstOrNull ?? ins.firstOrNull;
    } catch (_) {}
  }

  final mood = <double?>[];
  if (p.type == PeriodType.month) {
    final cis = {for (final c in await r.checkIns.between(p.start, p.end)) c.date: c.mood};
    for (var d = p.start; !d.isAfter(p.end); d = addDays(d, 1)) {
      final m = cis[ymd(d)];
      mood.add(m == null ? null : (m - 1) / 4);
    }
  }

  final trend = <double?>[];
  final yearStats = <(String, String, String)>[];
  if (p.type == PeriodType.year) {
    final ratings = await r.reviews.ratingsBetween(addDays(p.start, -7), p.end);
    for (var m = 1; m <= 12; m++) {
      final ms = DateTime(p.anchor.year, m, 1), me = DateTime(p.anchor.year, m + 1, 0);
      if (ms.isAfter(t)) {
        trend.add(null);
        continue;
      }
      final res = computeScores(
        areas: areas,
        activities: acts,
        logs: logs,
        ratings: ratings.where((x) => !parseYmd(x.weekStart).isBefore(addDays(ms, -6)) && !parseYmd(x.weekStart).isAfter(me)).toList(),
        from: ms,
        to: me,
        todayDate: t,
        weekStartDay: weekStart,
      );
      trend.add(res.lifeScore?.toDouble());
    }
    final yearLogs = await r.activities.logsBetween(p.start, end);
    final checkIns = await r.checkIns.between(p.start, end);
    final books = await r.books.countFinished(from: p.start, to: end);
    final bestStreak = streaks.isEmpty ? 0 : streaks.first.$2;
    yearStats.addAll([
      ('✅', '${yearLogs.where((l) => l.value > 0).length}', 'activities done'),
      ('📝', '${checkIns.length}', 'check-ins'),
      ('📚', '$books', 'books finished'),
      ('💰', formatMoneyCompact(invested, currency), 'invested'),
      ('🙏', '${checkIns.where((c) => (c.gratitude ?? '').isNotEmpty).length}', 'gratitudes'),
      ('🔥', '${bestStreak}d', 'best streak'),
    ]);
  }

  return HomeData(
    period: p,
    profile: profile,
    focusAreas: focus,
    scores: now.areaScores,
    lifeScore: now.lifeScore,
    prevLifeScore: prev.lifeScore,
    doneToday: doneToday,
    dueToday: dailyDue.length,
    periodCompletion: p.type == PeriodType.day ? null : averageCompletion(acts, logs, p.start, p.end, weekStart: weekStart),
    spentCents: spent,
    budgetCents: await totalBudgetFor(r, p),
    investedCents: invested,
    portfolioCents: await r.investments.portfolioValueAt(end),
    timeMin: timeMin,
    priorities: p.type == PeriodType.day ? await r.priorities.forDate(p.anchor) : const [],
    checkIn: p.type == PeriodType.day ? await r.checkIns.get(p.anchor) : null,
    streaks: streaks.take(4).toList(),
    nudge: nudge,
    mood: mood,
    lifeTrend: trend,
    yearStats: yearStats,
    hasActivities: acts.isNotEmpty,
  );
});

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(periodProvider('home'));
    final name = ref.watch(profileProvider).valueOrNull?.name ?? '';
    return ListView(
      padding: pagePadding,
      children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${greeting()}${name.isEmpty ? '' : ', $name'} 👋', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              Text("Let's grow a little today", style: TextStyle(fontSize: 13, color: Pal.of(context).text2)),
            ]),
          ),
          IconButton.outlined(
            tooltip: 'Journal',
            icon: const Text('📓'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const JournalScreen())),
          ),
          IconButton.outlined(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
          ),
        ]),
        const SizedBox(height: 10),
        PeriodBar(period: period, onChanged: (p) => ref.read(periodProvider('home').notifier).state = p),
        asyncView(ref.watch(homeDataProvider(period)), (d) => _HomeBody(d)),
      ],
    );
  }
}

class _HomeBody extends ConsumerWidget {
  const _HomeBody(this.d);
  final HomeData d;

  void _goTab(WidgetRef ref, int tab, {String? money, String? stats}) {
    if (money != null) ref.read(moneySegProvider.notifier).state = money;
    if (stats != null) ref.read(statsSegProvider.notifier).state = stats;
    ref.read(tabIndexProvider.notifier).state = tab;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pal = Pal.of(context);
    final p = d.period;
    final currency = d.profile.currency;
    final children = <Widget>[];

    // Life Score + Life Wheel
    final wheelAreas = d.focusAreas;
    final wheelValues = [for (final a in wheelAreas) d.scores[a.id] ?? 0.0];
    children.add(AppCard(
      child: Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Life Score', style: TextStyle(fontSize: 12, color: pal.text2)),
              Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Text(d.lifeScore?.toString() ?? '–', style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w700, height: 1.1)),
                Text(' / 100', style: TextStyle(fontSize: 16, color: pal.muted)),
              ]),
              if (d.lifeScore != null && d.prevLifeScore != null)
                DeltaText(d.lifeScore! - d.prevLifeScore!, suffix: ' vs last ${p.type == PeriodType.day ? 'week' : p.noun}')
              else
                Text(d.hasActivities ? 'Log activities or rate your areas to see your score' : 'Follow a few activities to get started',
                    style: TextStyle(fontSize: 12, color: pal.muted)),
            ]),
          ),
          OutlinedButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WeeklyReviewScreen())),
            child: const Text('Rate areas'),
          ),
        ]),
        if (p.type == PeriodType.year && d.lifeTrend.any((v) => v != null)) ...[
          const SizedBox(height: 10),
          LineChart(values: d.lifeTrend, labels: monthShort, minValue: 0, maxValue: 100, format: (v) => '${v.round()}', labelEvery: 2),
        ],
        const SizedBox(height: 6),
        if (wheelAreas.length >= 3)
          Center(child: RadarChart(values: wheelValues, labels: [for (final a in wheelAreas) a.icon], size: 280))
        else
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text('Choose at least 3 focus areas in Settings to see your Life Wheel.', style: TextStyle(fontSize: 12, color: pal.muted)),
          ),
        Wrap(spacing: 6, runSpacing: 6, alignment: WrapAlignment.center, children: [
          for (final a in wheelAreas)
            ActionChip(
              visualDensity: VisualDensity.compact,
              label: Text('${a.icon} ${d.scores[a.id] == null ? '–' : d.scores[a.id]!.toStringAsFixed(1)}'),
              tooltip: a.name,
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AreaScreen(areaId: a.id))),
            ),
        ]),
        const SizedBox(height: 4),
        Text('Life Wheel · ${p.type == PeriodType.day ? 'this week' : p.label} · tap an area', style: TextStyle(fontSize: 11, color: pal.muted)),
      ]),
    ));

    // Summary cards
    final budgetMeta = d.budgetCents > 0 ? 'of ${formatMoney(d.budgetCents, currency)} budget' : 'no budget set';
    children.add(TileGrid(children: [
      StatTile(
        label: '✅ Activities',
        value: p.type == PeriodType.day ? '${d.doneToday} / ${d.dueToday}' : (d.periodCompletion == null ? '–' : formatPct(d.periodCompletion!)),
        meta: p.type == PeriodType.day
            ? (d.dueToday == 0 ? 'no daily activities' : '${formatPct(d.doneToday / d.dueToday)} done today')
            : 'avg completion',
        onTap: () => _goTab(ref, 1),
      ),
      StatTile(
        label: '💸 Spent',
        value: formatMoney(d.spentCents, currency, decimals: p.type == PeriodType.day),
        meta: budgetMeta,
        metaWidget: d.budgetCents > 0 ? Padding(padding: const EdgeInsets.only(bottom: 4), child: ProgressBar(d.spentCents / d.budgetCents, height: 5)) : null,
        onTap: () => _goTab(ref, 3, money: 'spending'),
      ),
      StatTile(
        label: '📈 Invested',
        value: formatMoney(d.investedCents, currency),
        meta: 'Portfolio ${formatMoney(d.portfolioCents, currency)}',
        onTap: () => _goTab(ref, 3, money: 'investment'),
      ),
      StatTile(
        label: '⏱️ Time',
        value: formatMinutes(d.timeMin),
        meta: 'logged this ${p.noun}',
        onTap: () => _goTab(ref, 4, stats: 'time'),
      ),
    ]));

    if (!d.hasActivities) {
      children.add(AppCard(
        color: pal.accentSoft,
        child: EmptyHint(
          'Start by following a few daily activities, like drinking water or reading 20 pages.',
          actionLabel: 'Add activities',
          onAction: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AddActivityScreen())),
        ),
      ));
    }

    if (p.type == PeriodType.day) {
      final isToday = p.anchor == today();
      children.add(AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardHeader(
            "Today's focus",
            trailing: TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PrioritiesScreen())),
              child: const Text('Edit'),
            ),
          ),
          if (d.priorities.isEmpty)
            const EmptyHint('Set your top 3 priorities in the daily check-in.')
          else
            for (final pr in d.priorities.take(3))
              InkWell(
                onTap: () async {
                  await ref.read(reposProvider).priorities.update(pr.copyWith(done: !pr.done));
                  await afterChange(ref);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    Icon(pr.done ? Icons.check_circle : Icons.radio_button_unchecked, color: pr.done ? Pal.good : pal.axis),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(pr.title,
                          style: TextStyle(decoration: pr.done ? TextDecoration.lineThrough : null, color: pr.done ? pal.muted : null)),
                    ),
                  ]),
                ),
              ),
        ]),
      ));
      if (isToday) {
        final ci = d.checkIn;
        children.add(AppCard(
          color: pal.accentSoft,
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CheckInScreen())),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(ci == null ? 'Daily check-in' : 'Checked in ✓', style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(
                  ci == null
                      ? 'Mood, sleep, gratitude · 60 seconds'
                      : 'Mood ${ci.mood ?? '–'}/5 · Sleep ${ci.sleepHours == null ? '–' : '${formatNum(ci.sleepHours!)}h'}',
                  style: TextStyle(fontSize: 12, color: pal.text2),
                ),
              ]),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CheckInScreen())),
              child: Text(ci == null ? 'Start' : 'Edit'),
            ),
          ]),
        ));
      }
      if (d.streaks.isNotEmpty) {
        children.add(const SectionLabel('Streaks'));
        children.add(Wrap(spacing: 6, runSpacing: 6, children: [
          for (final s in d.streaks) Chip(label: Text('🔥 ${s.$1.title} · ${s.$2}d'), visualDensity: VisualDensity.compact),
        ]));
        children.add(const SizedBox(height: 12));
      }
      final n = d.nudge;
      if (n != null) {
        children.add(AppCard(
          onTap: () => _goTab(ref, 4, stats: 'insights'),
          child: Row(children: [
            Text(n.emoji, style: const TextStyle(fontSize: 22)),
            const SizedBox(width: 10),
            Expanded(child: Text(n.text, style: const TextStyle(fontSize: 13))),
          ]),
        ));
      }
    } else if (p.type == PeriodType.month) {
      LifeArea? best, weak;
      for (final a in d.focusAreas) {
        final s = d.scores[a.id];
        if (s == null) continue;
        if (best == null || s > (d.scores[best.id] ?? 0)) best = a;
        if (weak == null || s < (d.scores[weak.id] ?? 10)) weak = a;
      }
      if (best != null && weak != null) {
        children.add(TileGrid(children: [
          StatTile(label: '🏆 Best area', value: '${best.icon} ${d.scores[best.id]!.toStringAsFixed(1)}', meta: best.name),
          StatTile(label: '🎯 Needs attention', value: '${weak.icon} ${d.scores[weak.id]!.toStringAsFixed(1)}', meta: weak.name),
        ]));
      }
      if (d.mood.any((m) => m != null)) {
        final t = today();
        children.add(AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const CardHeader('Mood calendar', subtitle: 'from check-ins'),
            MonthHeatmap(
              year: p.anchor.year,
              month: p.anchor.month,
              values: d.mood,
              todayIndex: p.contains(t) ? t.day - 1 : null,
              tipFor: (i) => d.mood[i] == null ? 'No check-in' : '${fmtMonthDay(addDays(p.start, i))}: mood ${(d.mood[i]! * 4 + 1).round()}/5',
            ),
          ]),
        ));
      }
    } else {
      children.add(AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardHeader('${p.anchor.year} Year in Review'),
          TileGrid(columns: 3, children: [
            for (final (e, v, l) in d.yearStats)
              AppCard(
                margin: EdgeInsets.zero,
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                child: Column(children: [
                  Text(e),
                  FittedBox(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
                  Text(l, style: TextStyle(fontSize: 11, color: pal.muted), textAlign: TextAlign.center),
                ]),
              ),
          ]),
          OutlinedButton(onPressed: () => _goTab(ref, 4, stats: 'reports'), child: const Text('Open full report')),
        ]),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }
}
