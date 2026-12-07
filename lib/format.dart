import 'package:intl/intl.dart';

final _fmts = <int, NumberFormat>{};

String nf(num? v, [int d = 0]) => v == null || !v.isFinite
    ? '–'
    : _fmts
          .putIfAbsent(
            d,
            () => NumberFormat('#,##0${d > 0 ? '.${'0' * d}' : ''}', 'en_US'),
          )
          .format(v);
String tl(num? v) => '${nf(v)} ₺';
String usd(num? v) => '\$${nf(v)}';
String usd2(num? v) => '\$${nf(v, 2)}';

/// YYYY-MM-DD -> DD.MM.YYYY; YYYY-MM -> "July 2026"; YYYY stays as it is.
String fmtD(String s) => s.length >= 10
    ? '${s.substring(8, 10)}.${s.substring(5, 7)}.${s.substring(0, 4)}'
    : s.length == 7
    ? fmtMonth(s)
    : s;

String eur(num? v) => '€${nf(v)}';

/// A total in a reporting currency ('USD', 'EUR' or 'TL').
String cm(num? v, String cur, [int d = 0]) => switch (cur) {
  'EUR' => '€${nf(v, d)}',
  'TL' => '${nf(v, d)} ₺',
  _ => '\$${nf(v, d)}',
};

/// An amount in its own currency, with decimals only when it has them.
String amt(num? v, String pb) {
  final d = v != null && v % 1 != 0 ? 2 : 0;
  return switch (pb) {
    'USD' => '\$${nf(v, d)}',
    'EUR' => '€${nf(v, d)}',
    _ => '${nf(v, d)} ₺',
  };
}

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// "2026-07" as "July 2026".
String fmtMonth(String ym) {
  final m = int.tryParse(ym.length >= 7 ? ym.substring(5, 7) : '');
  if (m == null || m < 1 || m > 12) return ym;
  return '${_months[m - 1]} ${ym.substring(0, 4)}';
}
