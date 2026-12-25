import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../domain/badges.dart';
import '../../domain/dates.dart';
import '../../domain/insights.dart';
import '../../domain/scoring.dart';
import '../../services/pdf_service.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/loaders.dart';
import '../../state/providers.dart';
import '../time/time_view.dart';

class StatsTab extends ConsumerWidget {
  const StatsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seg = ref.watch(statsSegProvider);
    return ListView(padding: pagePadding, children: [
      const Text('Stats', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      SegmentTabs(
        options: const {'time': 'Time', 'insights': 'Insights', 'reports': 'Reports'},
        selected: seg,
        onChanged: (v) => ref.read(statsSegProvider.notifier).state = v,
      ),
      switch (seg) {
        'insights' => const InsightsView(),
        'reports' => const ReportsView(),
        _ => const TimeView(),
      },
    ]);
  }
}

// ───────────────────────── Insights ─────────────────────────

final insightsProvider = FutureProvider<List<Insight>>((ref) async {
  ref.watch(revisionProvider);
  return buildInsights(ref.watch(reposProvider), currency: ref.watch(currencyProvider));
});

/// label, previous, current, delta direction (+1 better, -1 worse, 0 same / unknown)
typedef CompareRow = (String, String, String, int);

final compareProvider = FutureProvider<List<CompareRow>>((ref) async {
  ref.watch(revisionProvider);
  final r = ref.watch(reposProvider);
  final currency = ref.watch(currencyProvider);
  final weekStart = ref.watch(weekStartProvider);
  final t = today();
  final cur = Period(PeriodType.month, t);
  final prev = cur.shift(-1);
  final areas = await r.areas.all();
  final acts = await r.activities.activities(activeOnly: true);
  final learning = areas.where((a) => a.key == 'learning').map((a) => a.id).firstOrNull;

  Future<Map<String, num?>> stats(Period p) async {
    final end = p.end.isAfter(t) ? t : p.end;
    final scores = await loadScores(r, areas: areas, activities: acts, from: p.start, to: end, weekStart: weekStart);
    final logs = LogIndex(await r.activities.logsBetween(p.start, end));
    final txns = await r.money.txnsBetween(p.start, end);
    final buys = (await r.investments.txnsBetween(p.start, end)).where((x) => x.type == 'buy').fold<int>(0, (s, x) => s + x.amountCents);
    final entries = await r.time.entriesForDays(p.start, end);
    final cis = await r.checkIns.between(p.start, end);
    final sleeps = cis.map((c) => c.sleepHours).whereType<double>().toList();
    return {
      'life': scores.lifeScore,
      'completion': averageCompletion(acts, logs, p.start, end, weekStart: weekStart),
      'spent': txns.where((x) => x.type == TxnType.expense).fold<int>(0, (s, x) => s + x.amountCents),
      'invested': buys,
      'learning': entries.where((e) => e.areaId == learning).fold<int>(0, (s, e) => s + e.minutes),
      'sleep': sleeps.isEmpty ? null : sleeps.reduce((a, b) => a + b) / sleeps.length,
    };
  }

  final a = await stats(prev), b = await stats(cur);
  int dir(num? x, num? y, {bool higherBetter = true}) {
    if (x == null || y == null || x == y) return 0;
    return (y > x) == higherBetter ? 1 : -1;
  }

  String or(num? v, String Function(num) f) => v == null ? '–' : f(v);
  return [
    ('Life Score', or(a['life'], (v) => '$v'), or(b['life'], (v) => '$v'), dir(a['life'], b['life'])),
    ('Activities done', or(a['completion'], (v) => formatPct(v.toDouble())), or(b['completion'], (v) => formatPct(v.toDouble())), dir(a['completion'], b['completion'])),
    ('Spent', or(a['spent'], (v) => formatMoney(v.toInt(), currency)), or(b['spent'], (v) => formatMoney(v.toInt(), currency)), dir(a['spent'], b['spent'], higherBetter: false)),
    ('Invested', or(a['invested'], (v) => formatMoney(v.toInt(), currency)), or(b['invested'], (v) => formatMoney(v.toInt(), currency)), dir(a['invested'], b['invested'])),
    ('Learning time', or(a['learning'], (v) => formatMinutes(v.toInt())), or(b['learning'], (v) => formatMinutes(v.toInt())), dir(a['learning'], b['learning'])),
    ('Avg sleep', or(a['sleep'], (v) => '${v.toStringAsFixed(1)}h'), or(b['sleep'], (v) => '${v.toStringAsFixed(1)}h'), dir(a['sleep'], b['sleep'])),
  ];
});

class InsightsView extends ConsumerWidget {
  const InsightsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pal = Pal.of(context);
    final t = today();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      asyncView(ref.watch(insightsProvider), (list) {
        if (list.isEmpty) {
          return const AppCard(child: EmptyHint('Insights appear after a week or two of check-ins, activities and spending.'));
        }
        return Column(children: [
          for (final i in list)
            AppCard(
              child: Row(children: [
                Text(i.emoji, style: const TextStyle(fontSize: 24)),
                const SizedBox(width: 12),
                Expanded(child: Text(i.text, style: const TextStyle(fontSize: 14))),
              ]),
            ),
        ]);
      }),
      asyncView(ref.watch(compareProvider), (rows) {
        return AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CardHeader('${monthLong[t.month - 1]} vs ${monthLong[DateTime(t.year, t.month - 1).month - 1]}', subtitle: 'month to date'),
            Row(children: [
              const Expanded(child: SizedBox()),
              SizedBox(width: 80, child: Text('Last', textAlign: TextAlign.right, style: TextStyle(fontSize: 11, color: pal.muted))),
              SizedBox(width: 84, child: Text('This', textAlign: TextAlign.right, style: TextStyle(fontSize: 11, color: pal.muted))),
              const SizedBox(width: 24),
            ]),
            for (final (label, prev, cur, d) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
                  SizedBox(width: 80, child: Text(prev, textAlign: TextAlign.right, style: TextStyle(fontSize: 13, color: pal.muted))),
                  SizedBox(width: 84, child: Text(cur, textAlign: TextAlign.right, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))),
                  SizedBox(
                    width: 24,
                    child: Text(d > 0 ? '▲' : d < 0 ? '▼' : '–',
                        textAlign: TextAlign.right, style: TextStyle(color: d > 0 ? pal.up : d < 0 ? pal.down : pal.muted, fontWeight: FontWeight.w700)),
                  ),
                ]),
              ),
            Text('▲ better · ▼ worse (less spending counts as better)', style: TextStyle(fontSize: 11, color: pal.muted)),
          ]),
        );
      }),
    ]);
  }
}

// ───────────────────────── Reports ─────────────────────────

class XpInfo {
  XpInfo(this.xp, this.level);
  final int xp, level;
}

final xpProvider = FutureProvider<XpInfo>((ref) async {
  ref.watch(revisionProvider);
  final r = ref.watch(reposProvider);
  final xp = computeXp(
    completions: await r.activities.countLogs(),
    checkIns: await r.checkIns.count(),
    reviews: await r.reviews.countReviews(),
    goalsDone: await r.goals.countDone(),
  );
  return XpInfo(xp, levelForXp(xp));
});

final badgesProvider = FutureProvider<Map<String, String>>((ref) async {
  ref.watch(revisionProvider);
  return ref.watch(reposProvider).badges.all();
});

class ReportData {
  ReportData(this.title, this.subtitle, this.rows, this.highlights, this.asciiRows);
  final String title, subtitle;
  final List<(String, String)> rows;
  final List<String> highlights;

  /// Same rows with ASCII-only currency for the PDF.
  final List<(String, String)> asciiRows;
}

final reportProvider = FutureProvider.family<ReportData, Period>((ref, p) async {
  ref.watch(revisionProvider);
  final r = ref.watch(reposProvider);
  final currency = ref.watch(currencyProvider);
  final weekStart = ref.watch(weekStartProvider);
  final t = today();
  final end = p.end.isAfter(t) ? t : p.end;
  final areas = await r.areas.all();
  final acts = await r.activities.activities(activeOnly: true);
  final scores = await loadScores(r, areas: areas, activities: acts, from: p.start, to: end, weekStart: weekStart);
  final logsList = await r.activities.logsBetween(p.start, end);
  final logs = LogIndex(logsList);
  final completion = averageCompletion(acts, logs, p.start, end, weekStart: weekStart);
  final cis = await r.checkIns.between(p.start, end);
  final moods = cis.map((c) => c.mood).whereType<int>().toList();
  final sleeps = cis.map((c) => c.sleepHours).whereType<double>().toList();
  final txns = await r.money.txnsBetween(p.start, end);
  final spent = txns.where((x) => x.type == TxnType.expense).fold<int>(0, (s, x) => s + x.amountCents);
  final income = txns.where((x) => x.type == TxnType.income).fold<int>(0, (s, x) => s + x.amountCents);
  final invested = (await r.investments.txnsBetween(p.start, end)).where((x) => x.type == 'buy').fold<int>(0, (s, x) => s + x.amountCents);
  final timeMin = (await r.time.entriesForDays(p.start, end)).fold<int>(0, (s, e) => s + e.minutes);
  final books = await r.books.countFinished(from: p.start, to: end);
  final netWorth = await r.investments.portfolioValueAt(end) - await r.investments.liabilitiesAt(end);
  final badges = (await r.badges.all()).entries.where((e) => p.contains(parseYmd(e.value))).map((e) => badgeByKey(e.key)?.name).whereType<String>().toList();

  LifeArea? best, weak;
  for (final a in areas.where((a) => a.isFocus)) {
    final s = scores.areaScores[a.id];
    if (s == null) continue;
    if (best == null || s > (scores.areaScores[best.id] ?? 0)) best = a;
    if (weak == null || s < (scores.areaScores[weak.id] ?? 10)) weak = a;
  }

  final bestArea = best, weakArea = weak;
  List<(String, String)> rows(bool ascii) {
    String m(int c) => formatMoney(c, currency, ascii: ascii);
    return [
      ('Life Score', scores.lifeScore == null ? '-' : '${scores.lifeScore} / 100'),
      ('Activities completed', '${logsList.where((l) => l.value > 0).length}'),
      ('Average completion', completion == null ? '-' : formatPct(completion)),
      ('Daily check-ins', '${cis.length}'),
      ('Average mood', moods.isEmpty ? '-' : '${(moods.reduce((a, b) => a + b) / moods.length).toStringAsFixed(1)} / 5'),
      ('Average sleep', sleeps.isEmpty ? '-' : '${(sleeps.reduce((a, b) => a + b) / sleeps.length).toStringAsFixed(1)} h'),
      ('Income', m(income)),
      ('Spent', m(spent)),
      ('Saved', income > 0 ? '${m(income - spent)} (${formatPct((income - spent) / income)})' : m(income - spent)),
      ('Invested', m(invested)),
      ('Net worth', m(netWorth)),
      ('Time tracked', formatMinutes(timeMin)),
      ('Books finished', '$books'),
      if (bestArea != null) ('Best area', '${bestArea.name} (${scores.areaScores[bestArea.id]!.toStringAsFixed(1)})'),
      if (weakArea != null && weakArea != bestArea) ('Needs attention', '${weakArea.name} (${scores.areaScores[weakArea.id]!.toStringAsFixed(1)})'),
    ];
  }

  final highlights = <String>[
    if (badges.isNotEmpty) 'Badges earned: ${badges.join(', ')}',
    if (completion != null && completion >= 0.8) 'Excellent consistency: ${formatPct(completion)} of activities done.',
    if (income > 0 && (income - spent) / income >= 0.2) 'You saved at least 20% of your income.',
    if (books > 0) 'You finished $books book${books == 1 ? '' : 's'}.',
  ];
  final isYear = p.type == PeriodType.year;
  return ReportData(
    isYear ? '${p.anchor.year} Year in Review' : '${fmtMonthYear(p.anchor)} Summary',
    p.contains(t) ? 'So far (up to ${fmtMonthDay(t)})' : 'Full ${p.noun}',
    rows(false),
    highlights,
    rows(true),
  );
});

class ReportsView extends ConsumerWidget {
  const ReportsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pal = Pal.of(context);
    const key = 'reports';
    var period = ref.watch(periodProvider(key));
    if (period.type == PeriodType.day) period = period.withType(PeriodType.month);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      asyncView(ref.watch(xpProvider), (x) {
        final next = xpForLevel(x.level + 1), cur = xpForLevel(x.level);
        return AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Level ${x.level} · ${levelTitle(x.level)}', style: TextStyle(fontSize: 12, color: pal.text2)),
                  Text('${groupThousands(x.xp)} XP', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
                ]),
              ),
              Text(x.level >= 7 ? '🌳' : x.level >= 4 ? '🌿' : '🌱', style: const TextStyle(fontSize: 36)),
            ]),
            const SizedBox(height: 8),
            ProgressBar(next == cur ? 1 : (x.xp - cur) / (next - cur)),
            const SizedBox(height: 4),
            Text('${groupThousands(next - x.xp)} XP to level ${x.level + 1}', style: TextStyle(fontSize: 12, color: pal.muted)),
          ]),
        );
      }),
      asyncView(ref.watch(badgesProvider), (earned) {
        return AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CardHeader('Badges', subtitle: '${earned.length} of ${badgeDefs.length}'),
            TileGrid(columns: 3, children: [
              for (final b in badgeDefs)
                Tooltip(
                  message: b.description,
                  child: Opacity(
                    opacity: earned.containsKey(b.key) ? 1 : 0.35,
                    child: AppCard(
                      margin: EdgeInsets.zero,
                      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                      onTap: () => showSnack(context, '${b.emoji} ${b.name}: ${b.description}${earned.containsKey(b.key) ? ' · earned ${fmtMonthDay(parseYmd(earned[b.key]!))}' : ''}'),
                      child: Column(children: [
                        Text(earned.containsKey(b.key) ? b.emoji : '🔒', style: const TextStyle(fontSize: 24)),
                        const SizedBox(height: 4),
                        Text(b.name, style: const TextStyle(fontSize: 11), textAlign: TextAlign.center, maxLines: 2),
                      ]),
                    ),
                  ),
                ),
            ]),
          ]),
        );
      }),
      const SectionLabel('Reports'),
      SegmentTabs(
        options: const {'month': 'Monthly summary', 'year': 'Year in review'},
        selected: period.type == PeriodType.year ? 'year' : 'month',
        onChanged: (v) => ref.read(periodProvider(key).notifier).state = Period(v == 'year' ? PeriodType.year : PeriodType.month, today()),
      ),
      Row(children: [
        IconButton(icon: Icon(Icons.chevron_left, color: pal.accent), onPressed: () => ref.read(periodProvider(key).notifier).state = period.shift(-1)),
        Expanded(child: Text(period.label, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600))),
        IconButton(
          icon: Icon(Icons.chevron_right, color: period.canGoNext(today()) ? pal.accent : pal.grid),
          onPressed: period.canGoNext(today()) ? () => ref.read(periodProvider(key).notifier).state = period.shift(1) : null,
        ),
      ]),
      asyncView(ref.watch(reportProvider(period)), (rep) {
        return AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(rep.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            Text(rep.subtitle, style: TextStyle(fontSize: 12, color: pal.muted)),
            const SizedBox(height: 10),
            for (final (k, v) in rep.rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  Expanded(child: Text(k, style: TextStyle(fontSize: 13, color: pal.text2))),
                  Flexible(child: Text(v, textAlign: TextAlign.right, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
                ]),
              ),
            if (rep.highlights.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final h in rep.highlights) Text('✨ $h', style: const TextStyle(fontSize: 13)),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('Export PDF'),
              onPressed: () async {
                try {
                  await PdfService.shareReport(
                    title: rep.title,
                    subtitle: rep.subtitle,
                    rows: rep.asciiRows,
                    highlights: rep.highlights,
                    filename: '${rep.title.replaceAll(' ', '_')}.pdf',
                  );
                } catch (e) {
                  if (context.mounted) showSnack(context, 'Could not export PDF: $e');
                }
              },
            ),
          ]),
        );
      }),
    ]);
  }
}
