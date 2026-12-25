import '../data/models.dart';
import '../data/repos.dart';
import '../domain/dates.dart';
import '../domain/scoring.dart';

/// Date range used for scores: the Day view scores "this week" (design doc 4.1).
(DateTime, DateTime) scoreRangeFor(Period p, int weekStart) {
  if (p.type == PeriodType.day) {
    final ws = weekStartOf(p.anchor, startWeekday: weekStart);
    return (ws, addDays(ws, 6));
  }
  return (p.start, p.end);
}

/// The comparable previous range for deltas.
(DateTime, DateTime) previousRange(Period p, int weekStart) {
  if (p.type == PeriodType.day) {
    final ws = addDays(weekStartOf(p.anchor, startWeekday: weekStart), -7);
    return (ws, addDays(ws, 6));
  }
  final prev = p.shift(-1);
  return (prev.start, prev.end);
}

Future<ScoreResult> loadScores(
  Repos r, {
  required List<LifeArea> areas,
  required List<UserActivity> activities,
  required DateTime from,
  required DateTime to,
  required int weekStart,
}) async {
  final logs = LogIndex(await r.activities.logsBetween(from, to));
  final ratings = await r.reviews.ratingsBetween(weekStartOf(from, startWeekday: weekStart), to);
  return computeScores(
    areas: areas,
    activities: activities,
    logs: logs,
    ratings: ratings,
    from: from,
    to: to,
    todayDate: today(),
    weekStartDay: weekStart,
  );
}

/// Average completion of all active activities over a range (null when nothing was due).
double? averageCompletion(List<UserActivity> acts, LogIndex logs, DateTime from, DateTime to, {int weekStart = DateTime.monday}) {
  final pcts = <double>[];
  for (final a in acts.where((a) => a.active)) {
    final c = activityCompletion(a, logs, from, to, today(), weekStartDay: weekStart);
    if (c != null && c.due > 0) pcts.add(c.pct);
  }
  return pcts.isEmpty ? null : pcts.reduce((a, b) => a + b) / pcts.length;
}

/// Overall spending budget for a period, derived from the monthly / yearly "total" budget.
Future<int> totalBudgetFor(Repos r, Period p) async {
  final budgets = await r.money.budgets();
  int? monthly, yearly;
  for (final b in budgets.where((b) => b.category == 'total')) {
    if (b.period == 'monthly') monthly = b.amountCents;
    if (b.period == 'yearly') yearly = b.amountCents;
  }
  switch (p.type) {
    case PeriodType.day:
      final m = monthly ?? (yearly == null ? null : yearly ~/ 12);
      return m == null ? 0 : m ~/ daysInMonth(p.anchor.year, p.anchor.month);
    case PeriodType.month:
      return monthly ?? (yearly == null ? 0 : yearly ~/ 12);
    case PeriodType.year:
      return yearly ?? (monthly == null ? 0 : monthly * 12);
  }
}

/// Budget for one category, scaled to the period.
int categoryBudgetFor(List<Budget> budgets, String category, Period p) {
  int? monthly, yearly;
  for (final b in budgets.where((b) => b.category == category)) {
    if (b.period == 'monthly') monthly = b.amountCents;
    if (b.period == 'yearly') yearly = b.amountCents;
  }
  switch (p.type) {
    case PeriodType.day:
      final m = monthly ?? (yearly == null ? null : yearly ~/ 12);
      return m == null ? 0 : m ~/ daysInMonth(p.anchor.year, p.anchor.month);
    case PeriodType.month:
      return monthly ?? (yearly == null ? 0 : yearly ~/ 12);
    case PeriodType.year:
      return yearly ?? (monthly == null ? 0 : monthly * 12);
  }
}

/// Date that "mark done" should use for a monthly / yearly activity viewed in [p].
DateTime logDateForPeriod(Period p) {
  final t = today();
  return p.contains(t) ? t : (p.end.isAfter(t) ? t : p.end);
}

/// Greeting by hour.
String greeting() {
  final h = DateTime.now().hour;
  if (h < 12) return 'Good morning';
  if (h < 17) return 'Good afternoon';
  return 'Good evening';
}
