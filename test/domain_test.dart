import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/data/models.dart';
import 'package:life_manager/domain/dates.dart';
import 'package:life_manager/domain/scoring.dart';
import 'package:life_manager/shared/format.dart';

UserActivity act({
  int id = 1,
  String freq = Freq.daily,
  String type = InputType.checkbox,
  double? target,
  int times = 1,
  int? dueDay,
  int? dueMonth,
  DateTime? created,
}) =>
    UserActivity(
      id: id,
      areaId: 1,
      title: 'Test',
      frequency: freq,
      timesPerPeriod: times,
      inputType: type,
      target: target,
      aggType: Agg.count,
      dueDay: dueDay,
      dueMonth: dueMonth,
      createdAt: created ?? DateTime(2026, 1, 1),
    );

ActivityLog log(String date, double value, {int activityId = 1}) =>
    ActivityLog(id: 0, userActivityId: activityId, date: date, value: value);

void main() {
  group('dates', () {
    test('ymd round trip', () {
      final d = DateTime(2026, 12, 25);
      expect(ymd(d), '2026-12-25');
      expect(parseYmd('2026-12-25'), d);
    });

    test('week start (Monday and Sunday)', () {
      final fri = DateTime(2026, 12, 25);
      expect(weekStartOf(fri), DateTime(2026, 12, 21));
      expect(weekStartOf(fri, startWeekday: DateTime.sunday), DateTime(2026, 12, 20));
    });

    test('period bounds and shift', () {
      final m = Period(PeriodType.month, DateTime(2026, 2, 14));
      expect(m.start, DateTime(2026, 2, 1));
      expect(m.end, DateTime(2026, 2, 28));
      expect(m.shift(1).start, DateTime(2026, 3, 1));
      final y = Period(PeriodType.year, DateTime(2026, 6, 1));
      expect(y.length, 365);
      expect(Period(PeriodType.day, DateTime(2026, 1, 1)).shift(-1).anchor, DateTime(2025, 12, 31));
    });

    test('daysBetween is DST-safe', () {
      expect(daysBetween(DateTime(2026, 3, 1), DateTime(2026, 4, 1)), 31);
    });
  });

  group('format', () {
    test('money', () {
      expect(formatMoney(184050, 'USD'), r'$1,841');
      expect(formatMoney(4250, 'USD', decimals: true), r'$42.50');
      expect(formatMoney(100000, 'EUR', ascii: true), 'EUR 1,000');
      expect(parseMoney('1,200.5'), 120050);
      expect(parseMoney('abc'), isNull);
    });

    test('minutes', () {
      expect(formatMinutes(45), '45m');
      expect(formatMinutes(870), '14h 30m');
      expect(formatMinutes(600), '10h');
    });
  });

  group('scoring', () {
    test('isLogDone respects targets', () {
      expect(isLogDone(act(), 1), isTrue);
      expect(isLogDone(act(type: InputType.number, target: 8), 6), isFalse);
      expect(isLogDone(act(type: InputType.number, target: 8), 8), isTrue);
      expect(isLogDone(act(type: InputType.number), 3), isTrue);
    });

    test('daily completion counts only days up to today', () {
      final a = act();
      final logs = LogIndex([log('2026-12-01', 1), log('2026-12-02', 1), log('2026-12-04', 1)]);
      final c = activityCompletion(a, logs, DateTime(2026, 12, 1), DateTime(2026, 12, 31), DateTime(2026, 12, 4))!;
      expect(c.due, 4);
      expect(c.score, 3);
      expect(c.pct, 0.75);
    });

    test('completion starts at creation date', () {
      final a = act(created: DateTime(2026, 12, 3));
      final logs = LogIndex([log('2026-12-03', 1)]);
      final c = activityCompletion(a, logs, DateTime(2026, 12, 1), DateTime(2026, 12, 31), DateTime(2026, 12, 4))!;
      expect(c.due, 2);
      expect(c.pct, 0.5);
    });

    test('weekly completion uses times per week', () {
      final a = act(freq: Freq.weekly, times: 3);
      // Week of Dec 7-13: 2 of 3 done. Week of Dec 14-20: 3 of 3 done.
      final logs = LogIndex([
        log('2026-12-07', 1), log('2026-12-09', 1),
        log('2026-12-14', 1), log('2026-12-15', 1), log('2026-12-16', 1),
      ]);
      final c = activityCompletion(a, logs, DateTime(2026, 12, 7), DateTime(2026, 12, 20), DateTime(2026, 12, 25))!;
      expect(c.due, 2);
      expect(c.score, closeTo(2 / 3 + 1, 1e-9));
    });

    test('monthly activity is only due after its due date', () {
      final a = act(freq: Freq.monthly, dueDay: 28);
      final none = LogIndex([]);
      expect(activityCompletion(a, none, DateTime(2026, 12, 1), DateTime(2026, 12, 31), DateTime(2026, 12, 25)), isNull);
      final c = activityCompletion(a, none, DateTime(2026, 12, 1), DateTime(2026, 12, 31), DateTime(2026, 12, 29))!;
      expect(c.due, 1);
      expect(c.pct, 0);
    });

    test('area score blends completion and rating 50/50', () {
      expect(combineAreaScore(0.8, 6), 7);
      expect(combineAreaScore(0.5, null), 5);
      expect(combineAreaScore(null, 9), 9);
      expect(combineAreaScore(null, null), isNull);
    });

    test('life score averages focus areas', () {
      final areas = [
        LifeArea(id: 1, key: 'health', name: 'H', icon: '💪', sortOrder: 0, isFocus: true),
        LifeArea(id: 2, key: 'mind', name: 'M', icon: '🧠', sortOrder: 1, isFocus: true),
        LifeArea(id: 3, key: 'home', name: 'Ho', icon: '🏠', sortOrder: 2, isFocus: false),
      ];
      final ratings = [
        AreaRating(areaId: 1, weekStart: '2026-12-21', rating: 8),
        AreaRating(areaId: 2, weekStart: '2026-12-21', rating: 6),
        AreaRating(areaId: 3, weekStart: '2026-12-21', rating: 1),
      ];
      final r = computeScores(
        areas: areas,
        activities: const [],
        logs: LogIndex([]),
        ratings: ratings,
        from: DateTime(2026, 12, 21),
        to: DateTime(2026, 12, 27),
        todayDate: DateTime(2026, 12, 25),
      );
      expect(r.areaScores[1], 8);
      expect(r.lifeScore, 70); // (8 + 6) / 2 * 10, hidden area ignored
    });

    test('daily streak does not break on an unfinished today', () {
      final a = act();
      final logs = LogIndex([log('2026-12-22', 1), log('2026-12-23', 1), log('2026-12-24', 1)]);
      expect(streak(a, logs, DateTime(2026, 12, 25)), 3);
      final withToday = LogIndex([log('2026-12-23', 1), log('2026-12-24', 1), log('2026-12-25', 1)]);
      expect(streak(a, withToday, DateTime(2026, 12, 25)), 3);
    });

    test('aggregation types', () {
      expect(aggregate(Agg.sum, [1, 2, 3]), 6);
      expect(aggregate(Agg.avg, [2, 4]), 3);
      expect(aggregate(Agg.count, [0, 1, 2]), 2);
      expect(aggregate(Agg.last, [5, 7]), 7);
      expect(aggregate(Agg.sum, []), isNull);
    });

    test('XP and levels', () {
      expect(computeXp(completions: 10, checkIns: 5, reviews: 1, goalsDone: 1), 100 + 100 + 50 + 100);
      expect(levelForXp(0), 1);
      expect(levelForXp(100), 2);
      expect(levelForXp(400), 3);
      expect(xpForLevel(3), 400);
    });
  });

  group('models', () {
    test('recurring item advances due date', () {
      final r = RecurringItem(kind: RecurringKind.expense, title: 'Rent', amountCents: 1, frequency: Freq.monthly, nextDue: '2026-01-31');
      expect(r.advancedDue(), '2026-02-28');
      final y = RecurringItem(kind: RecurringKind.expense, title: 'Insurance', amountCents: 1, frequency: Freq.yearly, nextDue: '2026-03-01');
      expect(y.advancedDue(), '2027-03-01');
    });

    test('contact overdue and birthday', () {
      final c = Contact(name: 'Ahmed', birthday: '12-29', contactEveryDays: 14, lastContacted: '2026-12-01');
      final t = DateTime(2026, 12, 25);
      expect(c.isOverdue(t), isTrue);
      expect(c.daysToBirthday(t), 4);
    });
  });
}
