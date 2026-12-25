/// Number, money and duration formatting.
library;

const currencies = <String, String>{
  'USD': r'$',
  'EUR': '€',
  'GBP': '£',
  'INR': '₹',
  'PKR': 'Rs ',
  'AED': 'AED ',
  'SAR': 'SAR ',
  'CAD': r'C$',
  'AUD': r'A$',
  'JPY': '¥',
  'CNY': '¥',
  'BDT': '৳',
  'NGN': '₦',
  'ZAR': 'R ',
  'MYR': 'RM ',
  'SGD': r'S$',
  'TRY': '₺',
  'EGP': 'E£',
};

String currencySymbol(String code) => currencies[code] ?? '$code ';

String groupThousands(int n) {
  final s = n.abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return (n < 0 ? '-' : '') + b.toString();
}

/// Formats integer cents. [ascii] uses the currency code (for PDF export).
String formatMoney(int cents, String currency, {bool decimals = false, bool ascii = false}) {
  final neg = cents < 0;
  final c = cents.abs();
  final String body;
  if (decimals) {
    body = '${groupThousands(c ~/ 100)}.${(c % 100).toString().padLeft(2, '0')}';
  } else {
    body = groupThousands((c + 50) ~/ 100);
  }
  final sym = ascii ? '$currency ' : currencySymbol(currency);
  return '${neg ? '-' : ''}$sym$body';
}

/// Compact money for chart labels, e.g. $12.4k.
String formatMoneyCompact(int cents, String currency) {
  final v = cents / 100;
  final sym = currencySymbol(currency).trim();
  if (v.abs() >= 1000000) return '$sym${(v / 1000000).toStringAsFixed(1)}M';
  if (v.abs() >= 1000) return '$sym${(v / 1000).toStringAsFixed(1)}k';
  return '$sym${v.round()}';
}

/// Parses user input like "12.50" or "1,200" into cents.
int? parseMoney(String input) {
  final cleaned = input.replaceAll(',', '').trim();
  if (cleaned.isEmpty) return null;
  final v = double.tryParse(cleaned);
  if (v == null || v < 0) return null;
  return (v * 100).round();
}

/// 870 -> "14h 30m", 45 -> "45m", 600 -> "10h".
String formatMinutes(int minutes) {
  if (minutes < 60) return '${minutes}m';
  final h = minutes ~/ 60, m = minutes % 60;
  if (h >= 100) return '${groupThousands(h)}h';
  return m == 0 ? '${h}h' : '${h}h ${m}m';
}

/// Formats a number without trailing ".0".
String formatNum(double v, {int maxDecimals = 1}) {
  if (v == v.roundToDouble()) return groupThousands(v.round());
  return v.toStringAsFixed(maxDecimals);
}

String formatPct(double fraction) => '${(fraction * 100).round()}%';

/// Value with unit, e.g. "8,240 steps", "7.5 h", "30 min".
String formatValue(double v, String? unit) => unit == null || unit.isEmpty ? formatNum(v) : '${formatNum(v)} $unit';
