import 'dart:convert';

import '../domain/dates.dart';

/// Activity frequency values (stored as text).
abstract final class Freq {
  static const daily = 'daily', weekly = 'weekly', monthly = 'monthly', yearly = 'yearly';
  static const all = [daily, weekly, monthly, yearly];
}

/// Activity input types.
abstract final class InputType {
  static const checkbox = 'checkbox', number = 'number', duration = 'duration', rating = 'rating', money = 'money', text = 'text';
  static const all = [checkbox, number, duration, rating, money, text];
}

/// How an activity's values roll up over a period.
abstract final class Agg {
  static const avg = 'avg', sum = 'sum', count = 'count', last = 'last';
}

bool _b(Object? v) => (v as int? ?? 0) == 1;
int _i(bool v) => v ? 1 : 0;
double? _d(Object? v) => (v as num?)?.toDouble();

class Profile {
  Profile({required this.name, required this.currency, required this.coreValues, required this.createdAt});

  final String name;
  final String currency;
  final List<String> coreValues;
  final DateTime createdAt;

  factory Profile.fromMap(Map<String, Object?> m) => Profile(
        name: m['name'] as String,
        currency: m['currency'] as String,
        coreValues: m['core_values'] == null ? [] : List<String>.from(jsonDecode(m['core_values'] as String) as List),
        createdAt: parseIsoDateTime(m['created_at'] as String),
      );

  Map<String, Object?> toMap() => {
        'id': 1,
        'name': name,
        'currency': currency,
        'core_values': jsonEncode(coreValues),
        'created_at': isoDateTime(createdAt),
      };

  Profile copyWith({String? name, String? currency, List<String>? coreValues}) => Profile(
        name: name ?? this.name,
        currency: currency ?? this.currency,
        coreValues: coreValues ?? this.coreValues,
        createdAt: createdAt,
      );
}

class LifeArea {
  LifeArea({required this.id, required this.key, required this.name, required this.icon, required this.sortOrder, required this.isFocus});

  final int id;
  final String key, name, icon;
  final int sortOrder;
  final bool isFocus;

  factory LifeArea.fromMap(Map<String, Object?> m) => LifeArea(
        id: m['id'] as int,
        key: m['key'] as String,
        name: m['name'] as String,
        icon: m['icon'] as String,
        sortOrder: m['sort_order'] as int,
        isFocus: _b(m['is_focus']),
      );
}

class ActivityTemplate {
  ActivityTemplate({
    required this.id,
    required this.areaId,
    required this.title,
    required this.frequency,
    required this.inputType,
    this.unit,
    this.defaultTarget,
    required this.aggType,
  });

  final int id, areaId;
  final String title, frequency, inputType, aggType;
  final String? unit;
  final double? defaultTarget;

  factory ActivityTemplate.fromMap(Map<String, Object?> m) => ActivityTemplate(
        id: m['id'] as int,
        areaId: m['area_id'] as int,
        title: m['title'] as String,
        frequency: m['frequency'] as String,
        inputType: m['input_type'] as String,
        unit: m['unit'] as String?,
        defaultTarget: _d(m['default_target']),
        aggType: m['agg_type'] as String,
      );

  UserActivity toUserActivity() => UserActivity(
        templateId: id,
        areaId: areaId,
        title: title,
        frequency: frequency,
        inputType: inputType,
        unit: unit,
        target: defaultTarget,
        aggType: aggType,
        createdAt: DateTime.now(),
      );
}

class UserActivity {
  UserActivity({
    this.id,
    this.templateId,
    required this.areaId,
    required this.title,
    required this.frequency,
    this.timesPerPeriod = 1,
    required this.inputType,
    this.unit,
    this.target,
    required this.aggType,
    this.dueDay,
    this.dueMonth,
    this.reminderTime,
    this.active = true,
    required this.createdAt,
  });

  final int? id;
  final int? templateId;
  final int areaId;
  final String title, frequency, inputType, aggType;
  final int timesPerPeriod;
  final String? unit;
  final double? target;
  final int? dueDay, dueMonth;
  final String? reminderTime;
  final bool active;
  final DateTime createdAt;

  bool get isDailyLike => frequency == Freq.daily || frequency == Freq.weekly;

  factory UserActivity.fromMap(Map<String, Object?> m) => UserActivity(
        id: m['id'] as int,
        templateId: m['template_id'] as int?,
        areaId: m['area_id'] as int,
        title: m['title'] as String,
        frequency: m['frequency'] as String,
        timesPerPeriod: m['times_per_period'] as int? ?? 1,
        inputType: m['input_type'] as String,
        unit: m['unit'] as String?,
        target: _d(m['target']),
        aggType: m['agg_type'] as String,
        dueDay: m['due_day'] as int?,
        dueMonth: m['due_month'] as int?,
        reminderTime: m['reminder_time'] as String?,
        active: _b(m['active']),
        createdAt: parseIsoDateTime(m['created_at'] as String),
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'template_id': templateId,
        'area_id': areaId,
        'title': title,
        'frequency': frequency,
        'times_per_period': timesPerPeriod,
        'input_type': inputType,
        'unit': unit,
        'target': target,
        'agg_type': aggType,
        'due_day': dueDay,
        'due_month': dueMonth,
        'reminder_time': reminderTime,
        'active': _i(active),
        'created_at': isoDateTime(createdAt),
      };

  UserActivity copyWith({
    int? areaId,
    String? title,
    String? frequency,
    int? timesPerPeriod,
    String? inputType,
    String? unit,
    double? target,
    bool clearTarget = false,
    String? aggType,
    int? dueDay,
    int? dueMonth,
    bool clearDue = false,
    String? reminderTime,
    bool clearReminder = false,
    bool? active,
  }) =>
      UserActivity(
        id: id,
        templateId: templateId,
        areaId: areaId ?? this.areaId,
        title: title ?? this.title,
        frequency: frequency ?? this.frequency,
        timesPerPeriod: timesPerPeriod ?? this.timesPerPeriod,
        inputType: inputType ?? this.inputType,
        unit: unit ?? this.unit,
        target: clearTarget ? null : (target ?? this.target),
        aggType: aggType ?? this.aggType,
        dueDay: clearDue ? null : (dueDay ?? this.dueDay),
        dueMonth: clearDue ? null : (dueMonth ?? this.dueMonth),
        reminderTime: clearReminder ? null : (reminderTime ?? this.reminderTime),
        active: active ?? this.active,
        createdAt: createdAt,
      );
}

class ActivityLog {
  ActivityLog({required this.id, required this.userActivityId, required this.date, required this.value, this.note});

  final int id, userActivityId;
  final String date;
  final double value;
  final String? note;

  factory ActivityLog.fromMap(Map<String, Object?> m) => ActivityLog(
        id: m['id'] as int,
        userActivityId: m['user_activity_id'] as int,
        date: m['date'] as String,
        value: _d(m['value']) ?? 0,
        note: m['note'] as String?,
      );
}

class CheckIn {
  CheckIn({required this.date, this.mood, this.energy, this.stress, this.sleepHours, this.gratitude, List<int?>? answers})
      : answers = answers ?? List<int?>.filled(5, null);

  final String date;
  final int? mood, energy, stress;
  final double? sleepHours;
  final String? gratitude;

  /// Daily 5 Questions: body, learning, relationship, goals, values (1 yes / 0 no / null unanswered).
  final List<int?> answers;

  static const questionColumns = ['q_body', 'q_learning', 'q_relationship', 'q_goals', 'q_values'];

  factory CheckIn.fromMap(Map<String, Object?> m) => CheckIn(
        date: m['date'] as String,
        mood: m['mood'] as int?,
        energy: m['energy'] as int?,
        stress: m['stress'] as int?,
        sleepHours: _d(m['sleep_hours']),
        gratitude: m['gratitude'] as String?,
        answers: questionColumns.map((c) => m[c] as int?).toList(),
      );

  Map<String, Object?> toMap() => {
        'date': date,
        'mood': mood,
        'energy': energy,
        'stress': stress,
        'sleep_hours': sleepHours,
        'gratitude': gratitude,
        for (var i = 0; i < 5; i++) questionColumns[i]: answers[i],
      };
}

class DailyPriority {
  DailyPriority({this.id, required this.date, required this.title, this.areaId, this.important = true, this.urgent = false, this.done = false});

  final int? id;
  final String date, title;
  final int? areaId;
  final bool important, urgent, done;

  factory DailyPriority.fromMap(Map<String, Object?> m) => DailyPriority(
        id: m['id'] as int,
        date: m['date'] as String,
        title: m['title'] as String,
        areaId: m['area_id'] as int?,
        important: _b(m['important']),
        urgent: _b(m['urgent']),
        done: _b(m['done']),
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'date': date,
        'title': title,
        'area_id': areaId,
        'important': _i(important),
        'urgent': _i(urgent),
        'done': _i(done),
      };

  DailyPriority copyWith({String? title, bool? important, bool? urgent, bool? done}) => DailyPriority(
        id: id,
        date: date,
        title: title ?? this.title,
        areaId: areaId,
        important: important ?? this.important,
        urgent: urgent ?? this.urgent,
        done: done ?? this.done,
      );
}

class WeeklyReview {
  WeeklyReview({required this.weekStart, this.wentWell, this.toImprove, this.nextFocus});

  final String weekStart;
  final String? wentWell, toImprove, nextFocus;

  factory WeeklyReview.fromMap(Map<String, Object?> m) => WeeklyReview(
        weekStart: m['week_start'] as String,
        wentWell: m['went_well'] as String?,
        toImprove: m['to_improve'] as String?,
        nextFocus: m['next_focus'] as String?,
      );

  Map<String, Object?> toMap() => {'week_start': weekStart, 'went_well': wentWell, 'to_improve': toImprove, 'next_focus': nextFocus};
}

class AreaRating {
  AreaRating({required this.areaId, required this.weekStart, required this.rating});

  final int areaId;
  final String weekStart;
  final int rating;

  factory AreaRating.fromMap(Map<String, Object?> m) =>
      AreaRating(areaId: m['area_id'] as int, weekStart: m['week_start'] as String, rating: m['rating'] as int);
}

abstract final class GoalStatus {
  static const active = 'active', done = 'done', dropped = 'dropped';
}

class Goal {
  Goal({
    this.id,
    required this.areaId,
    required this.title,
    this.targetValue,
    this.currentValue = 0,
    this.unit,
    this.deadline,
    this.status = GoalStatus.active,
    required this.createdAt,
  });

  final int? id;
  final int areaId;
  final String title;
  final double? targetValue;
  final double currentValue;
  final String? unit;
  final String? deadline;
  final String status;
  final DateTime createdAt;

  factory Goal.fromMap(Map<String, Object?> m) => Goal(
        id: m['id'] as int,
        areaId: m['area_id'] as int,
        title: m['title'] as String,
        targetValue: _d(m['target_value']),
        currentValue: _d(m['current_value']) ?? 0,
        unit: m['unit'] as String?,
        deadline: m['deadline'] as String?,
        status: m['status'] as String,
        createdAt: parseIsoDateTime(m['created_at'] as String),
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'area_id': areaId,
        'title': title,
        'target_value': targetValue,
        'current_value': currentValue,
        'unit': unit,
        'deadline': deadline,
        'status': status,
        'created_at': isoDateTime(createdAt),
      };

  Goal copyWith({String? title, int? areaId, double? targetValue, double? currentValue, String? unit, String? deadline, String? status}) => Goal(
        id: id,
        areaId: areaId ?? this.areaId,
        title: title ?? this.title,
        targetValue: targetValue ?? this.targetValue,
        currentValue: currentValue ?? this.currentValue,
        unit: unit ?? this.unit,
        deadline: deadline ?? this.deadline,
        status: status ?? this.status,
        createdAt: createdAt,
      );
}

class Milestone {
  Milestone({required this.id, required this.goalId, required this.title, required this.done, required this.sortOrder});

  final int id, goalId, sortOrder;
  final String title;
  final bool done;

  factory Milestone.fromMap(Map<String, Object?> m) => Milestone(
        id: m['id'] as int,
        goalId: m['goal_id'] as int,
        title: m['title'] as String,
        done: _b(m['done']),
        sortOrder: m['sort_order'] as int,
      );
}

class JournalEntry {
  JournalEntry({this.id, required this.date, this.prompt, required this.text, required this.createdAt, this.areaIds = const []});

  final int? id;
  final String date;
  final String? prompt;
  final String text;
  final DateTime createdAt;
  final List<int> areaIds;

  factory JournalEntry.fromMap(Map<String, Object?> m, List<int> areaIds) => JournalEntry(
        id: m['id'] as int,
        date: m['date'] as String,
        prompt: m['prompt'] as String?,
        text: m['text'] as String,
        createdAt: parseIsoDateTime(m['created_at'] as String),
        areaIds: areaIds,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'date': date,
        'prompt': prompt,
        'text': text,
        'created_at': isoDateTime(createdAt),
      };
}

class Contact {
  Contact({this.id, required this.name, this.relation, this.birthday, this.contactEveryDays, this.lastContacted});

  final int? id;
  final String name;
  final String? relation;

  /// 'MM-DD' or 'YYYY-MM-DD'.
  final String? birthday;
  final int? contactEveryDays;
  final String? lastContacted;

  factory Contact.fromMap(Map<String, Object?> m) => Contact(
        id: m['id'] as int,
        name: m['name'] as String,
        relation: m['relation'] as String?,
        birthday: m['birthday'] as String?,
        contactEveryDays: m['contact_every_days'] as int?,
        lastContacted: m['last_contacted'] as String?,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'relation': relation,
        'birthday': birthday,
        'contact_every_days': contactEveryDays,
      };

  /// Month and day of the birthday, if set.
  (int, int)? get birthdayMonthDay {
    final b = birthday;
    if (b == null) return null;
    final p = b.split('-');
    if (p.length == 2) return (int.parse(p[0]), int.parse(p[1]));
    if (p.length == 3) return (int.parse(p[1]), int.parse(p[2]));
    return null;
  }

  /// Days until the next birthday (0 = today), or null.
  int? daysToBirthday(DateTime todayDate) {
    final md = birthdayMonthDay;
    if (md == null) return null;
    var next = DateTime(todayDate.year, md.$1, md.$2);
    if (next.isBefore(todayDate)) next = DateTime(todayDate.year + 1, md.$1, md.$2);
    return daysBetween(todayDate, next);
  }

  /// Days since last contact, or null if never contacted.
  int? daysSinceContact(DateTime todayDate) => lastContacted == null ? null : daysBetween(parseYmd(lastContacted!), todayDate);

  bool isOverdue(DateTime todayDate) {
    final every = contactEveryDays;
    if (every == null) return false;
    final since = daysSinceContact(todayDate);
    return since == null || since > every;
  }
}

class ContactInteraction {
  ContactInteraction({required this.id, required this.contactId, required this.date, this.type, this.note});

  final int id, contactId;
  final String date;
  final String? type, note;

  factory ContactInteraction.fromMap(Map<String, Object?> m) => ContactInteraction(
        id: m['id'] as int,
        contactId: m['contact_id'] as int,
        date: m['date'] as String,
        type: m['type'] as String?,
        note: m['note'] as String?,
      );
}

abstract final class BookStatus {
  static const toRead = 'to_read', reading = 'reading', finished = 'finished';
}

class Book {
  Book({this.id, required this.title, this.author, this.totalPages, this.pagesRead = 0, this.status = BookStatus.reading, this.startedOn, this.finishedOn});

  final int? id;
  final String title;
  final String? author;
  final int? totalPages;
  final int pagesRead;
  final String status;
  final String? startedOn, finishedOn;

  double get progress {
    if (status == BookStatus.finished) return 1;
    final t = totalPages;
    if (t == null || t <= 0) return 0;
    return (pagesRead / t).clamp(0, 1).toDouble();
  }

  factory Book.fromMap(Map<String, Object?> m) => Book(
        id: m['id'] as int,
        title: m['title'] as String,
        author: m['author'] as String?,
        totalPages: m['total_pages'] as int?,
        pagesRead: m['pages_read'] as int? ?? 0,
        status: m['status'] as String,
        startedOn: m['started_on'] as String?,
        finishedOn: m['finished_on'] as String?,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'title': title,
        'author': author,
        'total_pages': totalPages,
        'pages_read': pagesRead,
        'status': status,
        'started_on': startedOn,
        'finished_on': finishedOn,
      };

  Book copyWith({int? pagesRead, String? status, String? finishedOn}) => Book(
        id: id,
        title: title,
        author: author,
        totalPages: totalPages,
        pagesRead: pagesRead ?? this.pagesRead,
        status: status ?? this.status,
        startedOn: startedOn,
        finishedOn: finishedOn ?? this.finishedOn,
      );
}

abstract final class TxnType {
  static const income = 'income', expense = 'expense';
}

class Txn {
  Txn({this.id, required this.type, required this.amountCents, required this.category, this.isNeed = true, this.note, required this.date, this.recurringId});

  final int? id;
  final String type;
  final int amountCents;
  final String category;
  final bool isNeed;
  final String? note;
  final String date;
  final int? recurringId;

  factory Txn.fromMap(Map<String, Object?> m) => Txn(
        id: m['id'] as int,
        type: m['type'] as String,
        amountCents: m['amount_cents'] as int,
        category: m['category'] as String,
        isNeed: _b(m['is_need']),
        note: m['note'] as String?,
        date: m['date'] as String,
        recurringId: m['recurring_id'] as int?,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'type': type,
        'amount_cents': amountCents,
        'category': category,
        'is_need': _i(isNeed),
        'note': note,
        'date': date,
        'recurring_id': recurringId,
      };
}

class Budget {
  Budget({required this.id, required this.category, required this.amountCents, required this.period});

  final int id;
  final String category, period;
  final int amountCents;

  factory Budget.fromMap(Map<String, Object?> m) => Budget(
        id: m['id'] as int,
        category: m['category'] as String,
        amountCents: m['amount_cents'] as int,
        period: m['period'] as String,
      );
}

abstract final class RecurringKind {
  static const expense = 'expense', income = 'income', investment = 'investment';
}

class RecurringItem {
  RecurringItem({
    this.id,
    required this.kind,
    required this.title,
    required this.amountCents,
    this.category,
    this.investmentId,
    required this.frequency,
    required this.nextDue,
    this.active = true,
  });

  final int? id;
  final String kind, title, frequency, nextDue;
  final int amountCents;
  final String? category;
  final int? investmentId;
  final bool active;

  factory RecurringItem.fromMap(Map<String, Object?> m) => RecurringItem(
        id: m['id'] as int,
        kind: m['kind'] as String,
        title: m['title'] as String,
        amountCents: m['amount_cents'] as int,
        category: m['category'] as String?,
        investmentId: m['investment_id'] as int?,
        frequency: m['frequency'] as String,
        nextDue: m['next_due'] as String,
        active: _b(m['active']),
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'kind': kind,
        'title': title,
        'amount_cents': amountCents,
        'category': category,
        'investment_id': investmentId,
        'frequency': frequency,
        'next_due': nextDue,
        'active': _i(active),
      };

  /// Next due date after the current one.
  String advancedDue() {
    final d = parseYmd(nextDue);
    final n = switch (frequency) {
      Freq.weekly => addDays(d, 7),
      Freq.yearly => DateTime(d.year + 1, d.month, d.day),
      _ => DateTime(d.year, d.month + 1, d.day.clamp(1, daysInMonth(d.year, d.month + 1)).toInt()),
    };
    return ymd(n);
  }
}

abstract final class AssetType {
  static const all = ['stock', 'mutual_fund', 'gold', 'crypto', 'real_estate', 'savings', 'retirement', 'other'];
  static String label(String t) => const {
        'stock': 'Stocks',
        'mutual_fund': 'Mutual Funds',
        'gold': 'Gold',
        'crypto': 'Crypto',
        'real_estate': 'Real Estate',
        'savings': 'Savings / FD',
        'retirement': 'Retirement',
        'other': 'Other',
      }[t] ??
      t;
}

class Investment {
  Investment({this.id, required this.name, required this.assetType, this.goalId, required this.createdAt, this.investedCents = 0, this.valueCents = 0});

  final int? id;
  final String name, assetType;
  final int? goalId;
  final DateTime createdAt;

  /// Buys minus sells (computed).
  final int investedCents;

  /// Latest valuation (computed). Falls back to invested amount if never valued.
  final int valueCents;

  factory Investment.fromMap(Map<String, Object?> m) => Investment(
        id: m['id'] as int,
        name: m['name'] as String,
        assetType: m['asset_type'] as String,
        goalId: m['goal_id'] as int?,
        createdAt: parseIsoDateTime(m['created_at'] as String),
        investedCents: (m['invested_cents'] as int?) ?? 0,
        valueCents: (m['value_cents'] as int?) ?? (m['invested_cents'] as int?) ?? 0,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'asset_type': assetType,
        'goal_id': goalId,
        'created_at': isoDateTime(createdAt),
      };
}

class InvestmentTxn {
  InvestmentTxn({this.id, required this.investmentId, required this.type, required this.amountCents, required this.date});

  final int? id;
  final int investmentId;
  final String type; // buy | sell | dividend
  final int amountCents;
  final String date;

  factory InvestmentTxn.fromMap(Map<String, Object?> m) => InvestmentTxn(
        id: m['id'] as int,
        investmentId: m['investment_id'] as int,
        type: m['type'] as String,
        amountCents: m['amount_cents'] as int,
        date: m['date'] as String,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'investment_id': investmentId,
        'type': type,
        'amount_cents': amountCents,
        'date': date,
      };
}

abstract final class LiabilityType {
  static const all = ['loan', 'credit_card', 'mortgage', 'other'];
  static String label(String t) => const {'loan': 'Loan', 'credit_card': 'Credit card', 'mortgage': 'Mortgage', 'other': 'Other'}[t] ?? t;
}

class Liability {
  Liability({this.id, required this.name, required this.type, required this.createdAt, this.balanceCents = 0, this.startBalanceCents = 0});

  final int? id;
  final String name, type;
  final DateTime createdAt;
  final int balanceCents;
  final int startBalanceCents;

  double get paidFraction => startBalanceCents <= 0 ? 0 : (1 - balanceCents / startBalanceCents).clamp(0, 1).toDouble();

  factory Liability.fromMap(Map<String, Object?> m) => Liability(
        id: m['id'] as int,
        name: m['name'] as String,
        type: m['type'] as String,
        createdAt: parseIsoDateTime(m['created_at'] as String),
        balanceCents: (m['balance_cents'] as int?) ?? 0,
        startBalanceCents: (m['start_balance_cents'] as int?) ?? 0,
      );
}

abstract final class TimeSource {
  static const manual = 'manual', timer = 'timer', pomodoro = 'pomodoro', activity = 'activity';
}

class TimeEntry {
  TimeEntry({
    this.id,
    this.areaId,
    this.userActivityId,
    this.label,
    this.isProductive = true,
    this.source = TimeSource.manual,
    required this.start,
    this.end,
    this.durationMin,
  });

  final int? id;
  final int? areaId, userActivityId;
  final String? label;
  final bool isProductive;
  final String source;
  final DateTime start;
  final DateTime? end;
  final int? durationMin;

  bool get isRunning => end == null;

  int get minutes => durationMin ?? (end == null ? DateTime.now().difference(start).inMinutes : end!.difference(start).inMinutes);

  factory TimeEntry.fromMap(Map<String, Object?> m) => TimeEntry(
        id: m['id'] as int,
        areaId: m['area_id'] as int?,
        userActivityId: m['user_activity_id'] as int?,
        label: m['label'] as String?,
        isProductive: _b(m['is_productive']),
        source: m['source'] as String,
        start: parseIsoDateTime(m['start_time'] as String),
        end: m['end_time'] == null ? null : parseIsoDateTime(m['end_time'] as String),
        durationMin: m['duration_min'] as int?,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'area_id': areaId,
        'user_activity_id': userActivityId,
        'label': label,
        'is_productive': _i(isProductive),
        'source': source,
        'start_time': isoDateTime(start),
        'end_time': end == null ? null : isoDateTime(end!),
        'duration_min': durationMin,
      };
}
