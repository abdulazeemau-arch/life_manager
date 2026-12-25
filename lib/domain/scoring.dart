import 'dart:math';

import '../data/models.dart';
import 'dates.dart';

/// Whether a logged value counts as "done" for an activity.
bool isLogDone(UserActivity a, double value) {
  switch (a.inputType) {
    case InputType.checkbox:
      return value >= 1;
    case InputType.rating:
    case InputType.text:
      return value > 0;
    default:
      final t = a.target;
      return (t == null || t <= 0) ? value > 0 : value >= t;
  }
}

/// Fast lookup of log values: activity id -> date -> value.
class LogIndex {
  LogIndex(Iterable<ActivityLog> logs) {
    for (final l in logs) {
      _byActivity.putIfAbsent(l.userActivityId, () => {})[l.date] = l.value;
    }
  }

  final Map<int, Map<String, double>> _byActivity = {};

  Map<String, double> of(int activityId) => _byActivity[activityId] ?? const {};
  double? value(int activityId, DateTime d) => _byActivity[activityId]?[ymd(d)];

  bool doneOn(UserActivity a, DateTime d) {
    final v = value(a.id!, d);
    return v != null && isLogDone(a, v);
  }

  /// Number of done days for [a] in [from, to].
  int doneCount(UserActivity a, DateTime from, DateTime to) {
    var n = 0;
    of(a.id!).forEach((date, v) {
      final d = parseYmd(date);
      if (!d.isBefore(from) && !d.isAfter(to) && isLogDone(a, v)) n++;
    });
    return n;
  }

  bool doneIn(UserActivity a, DateTime from, DateTime to) => doneCount(a, from, to) > 0;

  /// Values for [a] within [from, to].
  List<double> valuesIn(UserActivity a, DateTime from, DateTime to) {
    final out = <double>[];
    of(a.id!).forEach((date, v) {
      final d = parseYmd(date);
      if (!d.isBefore(from) && !d.isAfter(to)) out.add(v);
    });
    return out;
  }

  /// Value of the latest log in [from, to].
  double? lastIn(UserActivity a, DateTime from, DateTime to) {
    String? best;
    double? val;
    of(a.id!).forEach((date, v) {
      final d = parseYmd(date);
      if (!d.isBefore(from) && !d.isAfter(to) && (best == null || date.compareTo(best!) > 0)) {
        best = date;
        val = v;
      }
    });
    return val;
  }
}

/// Completed periods vs due periods.
class Completion {
  const Completion(this.score, this.due);
  final double score;
  final int due;
  double get pct => due == 0 ? 0 : (score / due).clamp(0, 1).toDouble();
}

/// Completion of one activity over [from]..[to], counting only periods up to [todayDate]
/// and after the activity was created. Returns null if nothing was due.
Completion? activityCompletion(
  UserActivity a,
  LogIndex logs,
  DateTime from,
  DateTime to,
  DateTime todayDate, {
  int weekStartDay = DateTime.monday,
}) {
  final created = dateOnly(a.createdAt);
  final start = from.isBefore(created) ? created : dateOnly(from);
  final endCap = to.isAfter(todayDate) ? todayDate : dateOnly(to);
  if (start.isAfter(endCap)) return null;

  switch (a.frequency) {
    case Freq.daily:
      var due = 0, done = 0;
      for (var d = start; !d.isAfter(endCap); d = addDays(d, 1)) {
        due++;
        if (logs.doneOn(a, d)) done++;
      }
      return Completion(done.toDouble(), due);

    case Freq.weekly:
      return _weeklyCompletion(a, logs, start, endCap, todayDate, weekStartDay);

    case Freq.monthly:
      return _monthlyCompletion(a, logs, start, endCap, todayDate);

    case Freq.yearly:
      return _yearlyCompletion(a, logs, start, endCap, todayDate);
  }
  return null;
}

Completion? _weeklyCompletion(UserActivity a, LogIndex logs, DateTime start, DateTime endCap, DateTime todayDate, int weekStartDay) {
  final times = max(1, a.timesPerPeriod);
  var sum = 0.0;
  var weeks = 0;
  for (var ws = weekStartOf(start, startWeekday: weekStartDay); !ws.isAfter(endCap); ws = addDays(ws, 7)) {
    final we = addDays(ws, 6);
    final from2 = ws.isBefore(start) ? start : ws;
    final to2 = we.isAfter(endCap) ? endCap : we;
    final cnt = logs.doneCount(a, from2, to2);
    final weekOver = we.isBefore(todayDate);
    if (weekOver || cnt > 0) {
      weeks++;
      sum += min(cnt, times) / times;
    }
  }
  return weeks == 0 ? null : Completion(sum, weeks);
}

Completion? _monthlyCompletion(UserActivity a, LogIndex logs, DateTime start, DateTime endCap, DateTime todayDate) {
  var due = 0, done = 0;
  for (var m = DateTime(start.year, start.month, 1); !m.isAfter(endCap); m = DateTime(m.year, m.month + 1, 1)) {
    final last = daysInMonth(m.year, m.month);
    final monthEnd = DateTime(m.year, m.month, last);
    final dueDate = DateTime(m.year, m.month, min(a.dueDay ?? last, last));
    final isDone = logs.doneIn(a, m, monthEnd);
    if (isDone || todayDate.isAfter(dueDate)) {
      due++;
      if (isDone) done++;
    }
  }
  return due == 0 ? null : Completion(done.toDouble(), due);
}

Completion? _yearlyCompletion(UserActivity a, LogIndex logs, DateTime start, DateTime endCap, DateTime todayDate) {
  var due = 0, done = 0;
  for (var y = start.year; y <= endCap.year; y++) {
    final month = a.dueMonth ?? 12;
    final last = daysInMonth(y, month);
    final dueDate = DateTime(y, month, min(a.dueDay ?? last, last));
    final isDone = logs.doneIn(a, DateTime(y, 1, 1), DateTime(y, 12, 31));
    if (isDone || todayDate.isAfter(dueDate)) {
      due++;
      if (isDone) done++;
    }
  }
  return due == 0 ? null : Completion(done.toDouble(), due);
}

/// Combines completion (0..1) and self-rating (1..10) into an area score (0..10).
/// 50/50 when both exist; whichever exists otherwise; null when neither.
double? combineAreaScore(double? completionPct, double? ratingAvg) {
  final c = completionPct == null ? null : completionPct * 10;
  if (c != null && ratingAvg != null) return (c + ratingAvg) / 2;
  return c ?? ratingAvg;
}

class ScoreResult {
  ScoreResult(this.areaScores, this.areaCompletion, this.lifeScore);

  /// area id -> score 0..10 (null = no data)
  final Map<int, double?> areaScores;

  /// area id -> completion 0..1 (null = nothing due)
  final Map<int, double?> areaCompletion;

  /// 0..100, null when no focus area has data
  final int? lifeScore;
}

/// Area scores and Life Score over [from]..[to] (design doc 11.3).
ScoreResult computeScores({
  required List<LifeArea> areas,
  required List<UserActivity> activities,
  required LogIndex logs,
  required List<AreaRating> ratings,
  required DateTime from,
  required DateTime to,
  required DateTime todayDate,
  int weekStartDay = DateTime.monday,
}) {
  final scores = <int, double?>{};
  final completion = <int, double?>{};
  for (final area in areas) {
    final pcts = <double>[];
    for (final a in activities.where((a) => a.active && a.areaId == area.id)) {
      final c = activityCompletion(a, logs, from, to, todayDate, weekStartDay: weekStartDay);
      if (c != null && c.due > 0) pcts.add(c.pct);
    }
    final comp = pcts.isEmpty ? null : pcts.reduce((a, b) => a + b) / pcts.length;
    final rs = ratings.where((r) => r.areaId == area.id).map((r) => r.rating).toList();
    final rating = rs.isEmpty ? null : rs.reduce((a, b) => a + b) / rs.length;
    completion[area.id] = comp;
    scores[area.id] = combineAreaScore(comp, rating);
  }
  final focusScores = areas.where((a) => a.isFocus).map((a) => scores[a.id]).whereType<double>().toList();
  final life = focusScores.isEmpty ? null : (focusScores.reduce((a, b) => a + b) / focusScores.length * 10).round();
  return ScoreResult(scores, completion, life);
}

/// Share of daily activities done on [d] (null if none were due).
double? dayCompletion(List<UserActivity> activities, LogIndex logs, DateTime d) {
  final due = activities.where((a) => a.active && a.frequency == Freq.daily && !dateOnly(a.createdAt).isAfter(d)).toList();
  if (due.isEmpty) return null;
  return due.where((a) => logs.doneOn(a, d)).length / due.length;
}

/// Consecutive completed periods, counting back from the current one.
/// The current period only counts once completed; it never breaks a streak.
int streak(UserActivity a, LogIndex logs, DateTime todayDate, {int weekStartDay = DateTime.monday}) {
  var n = 0;
  switch (a.frequency) {
    case Freq.daily:
      var d = todayDate;
      if (!logs.doneOn(a, d)) d = addDays(d, -1);
      while (n < 3660 && logs.doneOn(a, d)) {
        n++;
        d = addDays(d, -1);
      }
      return n;
    case Freq.weekly:
      final times = max(1, a.timesPerPeriod);
      var ws = weekStartOf(todayDate, startWeekday: weekStartDay);
      bool metWeek(DateTime s) => logs.doneCount(a, s, addDays(s, 6)) >= times;
      if (!metWeek(ws)) ws = addDays(ws, -7);
      while (n < 520 && metWeek(ws)) {
        n++;
        ws = addDays(ws, -7);
      }
      return n;
    case Freq.monthly:
      var m = DateTime(todayDate.year, todayDate.month, 1);
      bool metMonth(DateTime s) => logs.doneIn(a, s, DateTime(s.year, s.month + 1, 0));
      if (!metMonth(m)) m = DateTime(m.year, m.month - 1, 1);
      while (n < 240 && metMonth(m)) {
        n++;
        m = DateTime(m.year, m.month - 1, 1);
      }
      return n;
    case Freq.yearly:
      var y = todayDate.year;
      bool metYear(int yr) => logs.doneIn(a, DateTime(yr, 1, 1), DateTime(yr, 12, 31));
      if (!metYear(y)) y--;
      while (n < 50 && metYear(y)) {
        n++;
        y--;
      }
      return n;
  }
  return 0;
}

/// Bounds of the current period of an activity's frequency containing [d].
(DateTime, DateTime) currentPeriodOf(UserActivity a, DateTime d, {int weekStartDay = DateTime.monday}) {
  switch (a.frequency) {
    case Freq.weekly:
      final ws = weekStartOf(d, startWeekday: weekStartDay);
      return (ws, addDays(ws, 6));
    case Freq.monthly:
      return (DateTime(d.year, d.month, 1), DateTime(d.year, d.month + 1, 0));
    case Freq.yearly:
      return (DateTime(d.year, 1, 1), DateTime(d.year, 12, 31));
    default:
      return (dateOnly(d), dateOnly(d));
  }
}

/// Due date of a monthly / yearly activity within the period containing [d].
DateTime? dueDateOf(UserActivity a, DateTime d) {
  if (a.frequency == Freq.monthly) {
    final last = daysInMonth(d.year, d.month);
    return DateTime(d.year, d.month, min(a.dueDay ?? last, last));
  }
  if (a.frequency == Freq.yearly) {
    final m = a.dueMonth ?? 12;
    final last = daysInMonth(d.year, m);
    return DateTime(d.year, m, min(a.dueDay ?? last, last));
  }
  return null;
}

/// Rolls values up by aggregation type.
double? aggregate(String agg, List<double> values) {
  if (values.isEmpty) return null;
  switch (agg) {
    case Agg.avg:
      return values.reduce((a, b) => a + b) / values.length;
    case Agg.sum:
      return values.reduce((a, b) => a + b);
    case Agg.count:
      return values.where((v) => v > 0).length.toDouble();
    case Agg.last:
      return values.last;
  }
  return null;
}

/// XP rules: +10 per activity completion, +20 per check-in, +50 per weekly review, +100 per goal completed.
int computeXp({required int completions, required int checkIns, required int reviews, required int goalsDone}) =>
    completions * 10 + checkIns * 20 + reviews * 50 + goalsDone * 100;

/// Level = floor(sqrt(XP / 100)) + 1.
int levelForXp(int xp) => sqrt(xp / 100).floor() + 1;

/// XP needed to reach the next level.
int xpForLevel(int level) => (level - 1) * (level - 1) * 100;

String levelTitle(int level) => switch (level) {
      <= 1 => 'Seedling',
      2 => 'Sprout',
      3 => 'Sapling',
      4 => 'Growing',
      5 => 'Rooted',
      6 => 'Blooming',
      7 => 'Consistent Grower',
      8 => 'Strong Oak',
      9 => 'Evergreen',
      _ => 'Forest Keeper',
    };
