// Historical dates: a past event is often known only to the month or the
// year. Such dates are stored as text in the same field as exact ones:
//   YYYY-MM-DD  exact day
//   YYYY-MM     month
//   YYYY        year
//   ''          unknown
// Finance (costs, payments, rates) stays strict: it needs an exact day.

enum DatePrecision { unknown, year, month, day }

final _day = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
final _month = RegExp(r'^(\d{4})-(\d{2})$');
final _year = RegExp(r'^(\d{4})$');

/// How precise a stored date is. Anything unreadable counts as unknown.
DatePrecision precisionOf(String s) {
  final t = s.trim();
  final d = _day.firstMatch(t);
  if (d != null) {
    final y = int.parse(d[1]!), m = int.parse(d[2]!), dd = int.parse(d[3]!);
    final p = DateTime(y, m, dd);
    return p.year == y && p.month == m && p.day == dd
        ? DatePrecision.day
        : DatePrecision.unknown;
  }
  final m = _month.firstMatch(t);
  if (m != null) {
    final mm = int.parse(m[2]!);
    return mm >= 1 && mm <= 12 ? DatePrecision.month : DatePrecision.unknown;
  }
  return _year.hasMatch(t) ? DatePrecision.year : DatePrecision.unknown;
}

bool isHistDate(String s) =>
    s.trim().isEmpty || precisionOf(s) != DatePrecision.unknown;

/// Reads a date as people write it in records: 2025-07-14, 14.07.2025,
/// 2025-07, 07.2025, 07/2025, 2025. Returns the stored form, or '' when
/// nothing usable is found.
String parseHistDate(String s) {
  final t = s.trim();
  for (final (re, f) in <(RegExp, String Function(Match))>[
    (
      RegExp(r'\b(\d{4})-(\d{1,2})-(\d{1,2})\b'),
      (m) => '${m[1]}-${_pad2(m[2]!)}-${_pad2(m[3]!)}',
    ),
    (
      RegExp(r'\b(\d{1,2})[./](\d{1,2})[./](\d{4})\b'),
      (m) => '${m[3]}-${_pad2(m[2]!)}-${_pad2(m[1]!)}',
    ),
    (RegExp(r'\b(\d{4})-(\d{1,2})\b'), (m) => '${m[1]}-${_pad2(m[2]!)}'),
    (RegExp(r'\b(\d{1,2})[./](\d{4})\b'), (m) => '${m[2]}-${_pad2(m[1]!)}'),
    (RegExp(r'\b(19\d{2}|20\d{2})\b'), (m) => m[1]!),
  ]) {
    final m = re.firstMatch(t);
    if (m == null) continue;
    final out = f(m);
    if (precisionOf(out) != DatePrecision.unknown) return out;
  }
  return '';
}

/// Days between two exact days (yyyy-mm-dd), or null when either is not
/// an exact day.
int? dayGap(String a, String b) {
  final x = a.length == 10 ? DateTime.tryParse(a) : null;
  final y = b.length == 10 ? DateTime.tryParse(b) : null;
  if (x == null || y == null) return null;
  return x.difference(y).inDays.abs();
}

String _pad2(String s) => s.padLeft(2, '0');

/// Adds [years] keeping the precision: a date known only as 2025 plus one
/// year is due 2026, never a precise day.
String addYearsHist(String s, int years) {
  switch (precisionOf(s)) {
    case DatePrecision.unknown:
      return '';
    case DatePrecision.year:
      return '${int.parse(s) + years}';
    case DatePrecision.month:
      return '${int.parse(s.substring(0, 4)) + years}${s.substring(4)}';
    case DatePrecision.day:
      final y = int.parse(s.substring(0, 4)) + years;
      final m = int.parse(s.substring(5, 7));
      var d = int.parse(s.substring(8, 10));
      // 29 February in a non-leap year becomes 28 February.
      while (DateTime(y, m, d).month != m) {
        d--;
      }
      return '$y-${_pad2('$m')}-${_pad2('$d')}';
  }
}

/// Sort key: earliest possible day, so 2025 sorts before 2025-03 and
/// 2025-03 before 2025-03-10. Unknown sorts first.
String histSortKey(String s) => switch (precisionOf(s)) {
  DatePrecision.unknown => '',
  DatePrecision.year => '$s-00-00',
  DatePrecision.month => '$s-00',
  DatePrecision.day => s,
};
