import '../data/models.dart';
import '../data/repos.dart';
import '../shared/format.dart';
import 'dates.dart';
import 'scoring.dart';

class Insight {
  const Insight(this.emoji, this.text, {this.isNudge = false});
  final String emoji;
  final String text;

  /// Nudges point at something to act on (shown on Home).
  final bool isNudge;
}

/// On-device insights across areas (design doc 8.6). Only returns insights with enough data.
Future<List<Insight>> buildInsights(Repos r, {required String currency}) async {
  final t = today();
  final out = <Insight>[];
  final areas = await r.areas.all();
  final acts = await r.activities.activities(activeOnly: true);

  // 1. Neglected focus area.
  final last = await r.activities.lastLogDateByArea();
  LifeArea? worst;
  var worstDays = 0;
  for (final a in areas.where((a) => a.isFocus)) {
    if (!acts.any((x) => x.areaId == a.id)) continue;
    final l = last[a.id];
    final created = acts.where((x) => x.areaId == a.id).map((x) => dateOnly(x.createdAt)).reduce((p, q) => p.isBefore(q) ? p : q);
    final days = l == null ? daysBetween(created, t) : daysBetween(parseYmd(l), t);
    if (days >= 5 && days > worstDays) {
      worst = a;
      worstDays = days;
    }
  }
  if (worst != null) {
    out.add(Insight('💡', "You haven't logged ${worst.icon} ${worst.name} in $worstDays days. A small step today counts!", isNudge: true));
  }

  // 2. Sleep vs mood (last 60 days of check-ins).
  final checkIns = await r.checkIns.between(addDays(t, -60), t);
  final hi = checkIns.where((c) => c.mood != null && (c.sleepHours ?? 0) >= 7).map((c) => c.mood!).toList();
  final lo = checkIns.where((c) => c.mood != null && c.sleepHours != null && c.sleepHours! < 7).map((c) => c.mood!).toList();
  if (hi.length >= 3 && lo.length >= 3) {
    final mh = hi.reduce((a, b) => a + b) / hi.length, ml = lo.reduce((a, b) => a + b) / lo.length;
    if (ml > 0 && mh > ml) {
      out.add(Insight('😴', 'On days you sleep 7+ hours, your mood is ${((mh - ml) / ml * 100).round()}% higher.'));
    }
  }

  // 3. Activity completion: this month vs last month.
  final thisStart = DateTime(t.year, t.month, 1);
  final prevStart = DateTime(t.year, t.month - 1, 1);
  final prevEnd = DateTime(t.year, t.month, 0);
  final logs = LogIndex(await r.activities.logsBetween(prevStart, t));
  double? avgCompletion(DateTime from, DateTime to) {
    final pcts = <double>[];
    for (final a in acts) {
      final c = activityCompletion(a, logs, from, to, t);
      if (c != null && c.due > 0) pcts.add(c.pct);
    }
    return pcts.isEmpty ? null : pcts.reduce((a, b) => a + b) / pcts.length;
  }

  final cNow = avgCompletion(thisStart, t), cPrev = avgCompletion(prevStart, prevEnd);
  if (cNow != null && cPrev != null && cPrev > 0) {
    final diff = ((cNow - cPrev) * 100).round();
    if (diff.abs() >= 3) {
      out.add(Insight(diff > 0 ? '📈' : '📉', 'Activity completion is ${diff > 0 ? 'up' : 'down'} ${diff.abs()} points vs last month (${formatPct(cNow)}).'));
    }
  }

  // 4. Most consistent weekday (last 8 weeks).
  final byWeekday = <int, List<double>>{};
  final logs8 = LogIndex(await r.activities.logsBetween(addDays(t, -56), t));
  for (var d = addDays(t, -56); d.isBefore(t); d = addDays(d, 1)) {
    final c = dayCompletion(acts, logs8, d);
    if (c != null) byWeekday.putIfAbsent(d.weekday, () => []).add(c);
  }
  if (byWeekday.length >= 5) {
    var bestDay = 1;
    var bestVal = -1.0;
    byWeekday.forEach((wd, vals) {
      final avg = vals.reduce((a, b) => a + b) / vals.length;
      if (avg > bestVal) {
        bestVal = avg;
        bestDay = wd;
      }
    });
    if (bestVal > 0) out.add(Insight('⭐', 'Your most consistent day is ${weekdayShort[bestDay - 1]} (${formatPct(bestVal)} of daily activities done).'));
  }

  // 5. Spending month-to-date vs same days last month.
  final txNow = await r.money.txnsBetween(thisStart, t);
  final sameDayPrev = DateTime(prevStart.year, prevStart.month, t.day.clamp(1, daysInMonth(prevStart.year, prevStart.month)).toInt());
  final txPrev = await r.money.txnsBetween(prevStart, sameDayPrev);
  int spent(List<Txn> l) => l.where((x) => x.type == TxnType.expense).fold(0, (s, x) => s + x.amountCents);
  int income(List<Txn> l) => l.where((x) => x.type == TxnType.income).fold(0, (s, x) => s + x.amountCents);
  final sNow = spent(txNow), sPrev = spent(txPrev);
  if (sPrev > 0 && sNow > 0) {
    final pct = ((sNow - sPrev) / sPrev * 100).round();
    if (pct.abs() >= 10) {
      out.add(Insight(pct < 0 ? '👏' : '💸', "You've spent ${pct.abs()}% ${pct < 0 ? 'less' : 'more'} so far this month than at this point last month."));
    }
  }

  // 6. Investment rate this month.
  final inc = income(txNow);
  if (inc > 0) {
    final buys = (await r.investments.txnsBetween(thisStart, t)).where((x) => x.type == 'buy').fold<int>(0, (s, x) => s + x.amountCents);
    if (buys > 0) out.add(Insight('💰', 'You invested ${formatPct(buys / inc)} of your income this month (${formatMoney(buys, currency)}).'));
  }

  // 7. Learning time this month vs last month.
  final learning = areas.where((a) => a.key == 'learning').map((a) => a.id).firstOrNull;
  if (learning != null) {
    int mins(List<TimeEntry> l) => l.where((e) => e.areaId == learning).fold(0, (s, e) => s + e.minutes);
    final lNow = mins(await r.time.entriesForDays(thisStart, t));
    final lPrev = mins(await r.time.entriesForDays(prevStart, sameDayPrev));
    if (lPrev >= 60) {
      final pct = ((lNow - lPrev) / lPrev * 100).round();
      if (pct.abs() >= 15) out.add(Insight('📚', 'Learning time is ${pct > 0 ? 'up' : 'down'} ${pct.abs()}% compared with last month.'));
    }
  }

  // 8. People to catch up with.
  final overdue = (await r.contacts.all()).where((c) => c.isOverdue(t)).toList();
  if (overdue.isNotEmpty) {
    out.add(Insight('❤️', overdue.length == 1 ? "It's time to catch up with ${overdue.first.name}." : '${overdue.length} people are due for a catch-up.', isNudge: true));
  }

  // 9. Budget alerts (monthly).
  final budgets = (await r.money.budgets()).where((b) => b.period == 'monthly' && b.category != 'total');
  for (final b in budgets) {
    final used = txNow.where((x) => x.type == TxnType.expense && x.category == b.category).fold<int>(0, (s, x) => s + x.amountCents);
    if (used >= b.amountCents * 0.9) {
      out.add(Insight('⚠️', '${Categories.label(b.category)} is at ${formatPct(used / b.amountCents)} of its monthly budget.', isNudge: true));
    }
  }
  return out;
}
