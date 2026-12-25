/// Date helpers. Dates are stored as 'YYYY-MM-DD', datetimes as 'YYYY-MM-DDTHH:MM:SS' (local time).
library;

const monthShort = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const monthLong = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];
const weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String _pad2(int n) => n.toString().padLeft(2, '0');

DateTime today() => dateOnly(DateTime.now());
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);
int daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

/// Whole days from [a] to [b] (DST-safe).
int daysBetween(DateTime a, DateTime b) =>
    DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

String ymd(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${_pad2(d.month)}-${_pad2(d.day)}';
DateTime parseYmd(String s) {
  final p = s.split('-');
  return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
}

String isoDateTime(DateTime d) => '${ymd(d)}T${_pad2(d.hour)}:${_pad2(d.minute)}:${_pad2(d.second)}';
DateTime parseIsoDateTime(String s) => DateTime.parse(s);

/// Start of the week containing [d]. [startWeekday] uses DateTime.monday..sunday.
DateTime weekStartOf(DateTime d, {int startWeekday = DateTime.monday}) {
  final diff = (d.weekday - startWeekday) % 7;
  return addDays(dateOnly(d), -diff);
}

String fmtDayLong(DateTime d) => '${weekdayShort[d.weekday - 1]}, ${monthShort[d.month - 1]} ${d.day}, ${d.year}';
String fmtMonthDay(DateTime d) => '${monthShort[d.month - 1]} ${d.day}';
String fmtMonthYear(DateTime d) => '${monthLong[d.month - 1]} ${d.year}';
String fmtHm(DateTime d) => '${_pad2(d.hour)}:${_pad2(d.minute)}';
String fmtHmParts(int h, int m) => '${_pad2(h)}:${_pad2(m)}';

/// 'HH:MM' -> (hour, minute), or null.
(int, int)? parseHm(String? s) {
  if (s == null) return null;
  final p = s.split(':');
  if (p.length != 2) return null;
  final h = int.tryParse(p[0]), m = int.tryParse(p[1]);
  if (h == null || m == null) return null;
  return (h, m);
}

enum PeriodType { day, month, year }

/// A Day / Month / Year period anchored at a date.
class Period {
  Period(this.type, DateTime anchor) : anchor = dateOnly(anchor);

  final PeriodType type;
  final DateTime anchor;

  DateTime get start => switch (type) {
        PeriodType.day => anchor,
        PeriodType.month => DateTime(anchor.year, anchor.month, 1),
        PeriodType.year => DateTime(anchor.year, 1, 1),
      };

  DateTime get end => switch (type) {
        PeriodType.day => anchor,
        PeriodType.month => DateTime(anchor.year, anchor.month + 1, 0),
        PeriodType.year => DateTime(anchor.year, 12, 31),
      };

  Period shift(int n) => switch (type) {
        PeriodType.day => Period(type, addDays(anchor, n)),
        PeriodType.month => Period(type, DateTime(anchor.year, anchor.month + n, 1)),
        PeriodType.year => Period(type, DateTime(anchor.year + n, 1, 1)),
      };

  Period withType(PeriodType t) => Period(t, anchor);

  bool contains(DateTime d) => !dateOnly(d).isBefore(start) && !dateOnly(d).isAfter(end);

  bool canGoNext(DateTime todayDate) => !shift(1).start.isAfter(todayDate);

  /// Number of days in the period (all days, including future ones).
  int get length => daysBetween(start, end) + 1;

  String get label => switch (type) {
        PeriodType.day => fmtDayLong(anchor),
        PeriodType.month => fmtMonthYear(anchor),
        PeriodType.year => '${anchor.year}',
      };

  String get noun => switch (type) {
        PeriodType.day => 'day',
        PeriodType.month => 'month',
        PeriodType.year => 'year',
      };

  @override
  bool operator ==(Object other) => other is Period && other.type == type && other.start == start;

  @override
  int get hashCode => Object.hash(type, start);
}
