// The garage's own exchange rates (owner, 2026-12-08): MK's Garage and the
// diecast app are independent apps. Before switching, the owner fills the
// garage's own table from the garage's own sources (workbook Kur sheets,
// TCMB files, TCMB fetch) and compares every car's totals on both tables.
// Nothing here reads or copies the diecast app's data.
import 'package:garage_money/garage_money.dart';

import 'calc.dart';
import 'models.dart';

/// A stored rate table ({d, u, e} rows) as sorted rates.
List<Rate> ratesFromRows(Object? rows) => [
  for (final r in (rows as List?) ?? const [])
    if (r is Map && r['u'] is num && r['e'] is num)
      Rate('${r['d']}', (r['u'] as num).toDouble(), (r['e'] as num).toDouble()),
]..sort((a, b) => a.date.compareTo(b.date));

/// Weekdays from [from] to [to] (YYYY-MM-DD) that [have] has no rate for:
/// the days to ask TCMB for. Weekends have no TCMB rate.
List<String> missingWeekdays(String from, String to, Set<String> have) {
  if (!isDay(from) || !isDay(to)) return const [];
  final out = <String>[];
  var d = DateTime.parse(from);
  final end = DateTime.parse(to);
  for (; !d.isAfter(end); d = d.add(const Duration(days: 1))) {
    final s = todayStr(d);
    if (d.weekday <= 5 && !have.contains(s)) out.add(s);
  }
  return out;
}

/// The earliest valid date any car cost or garage cost uses ('' if none).
String earliestCostDay(Iterable<String> dates) {
  final ok = [
    for (final d in dates)
      if (isDay(d)) d,
  ]..sort();
  return ok.isEmpty ? '' : ok.first;
}

/// One car's totals on the old shared table and on the garage's own.
class RateCompareRow {
  final Car car;
  final double spentOld, spentOwn, projectedOld, projectedOwn;
  final int undatedOld, undatedOwn;

  /// Cost days with an exact rate in the old table but not in the own one
  /// (the sum then uses the latest earlier own rate).
  final List<String> missingOwn;

  /// Cost days both tables have, with different values.
  final List<String> differs;
  const RateCompareRow(
    this.car, {
    required this.spentOld,
    required this.spentOwn,
    required this.projectedOld,
    required this.projectedOwn,
    required this.undatedOld,
    required this.undatedOwn,
    required this.missingOwn,
    required this.differs,
  });

  double get spentDiff => spentOwn - spentOld;
  double get projectedDiff => projectedOwn - projectedOld;

  /// Same to the cent, same costs valued, no day missing or different.
  bool get same =>
      spentDiff.abs() < .005 &&
      projectedDiff.abs() < .005 &&
      undatedOld == undatedOwn &&
      missingOwn.isEmpty &&
      differs.isEmpty;
}

/// Every car's totals on [old] and on [own], with the cost days that
/// differ. Writes nothing; [today] fixes the day for budget lines.
List<RateCompareRow> compareRates({
  required List<Car> cars,
  required List<Cost> Function(String car) costsOf,
  required List<Budget> Function(String car) budgetsOf,
  required List<Rate> old,
  required List<Rate> own,
  String? today,
}) {
  final mo = Money(old, today: today), mn = Money(own, today: today);
  final oldBy = {for (final r in old) r.date: r};
  final ownBy = {for (final r in own) r.date: r};
  return [
    for (final c in cars)
      () {
        final cs = costsOf(c.id), bs = budgetsOf(c.id);
        final a = carTotals(c, cs, bs, mo), b = carTotals(c, cs, bs, mn);
        final days = {
          for (final x in cs)
            if (x.tutar != null && isDay(x.tarih)) x.tarih,
        };
        final missing = <String>[], differs = <String>[];
        for (final d in days.toList()..sort()) {
          final o = oldBy[d], n = ownBy[d];
          if (o != null && n == null) missing.add(d);
          if (o != null &&
              n != null &&
              ((o.usd - n.usd).abs() > 1e-9 || (o.eur - n.eur).abs() > 1e-9)) {
            differs.add(d);
          }
        }
        return RateCompareRow(
          c,
          spentOld: a.spent,
          spentOwn: b.spent,
          projectedOld: a.projected,
          projectedOwn: b.projected,
          undatedOld: a.undated,
          undatedOwn: b.undated,
          missingOwn: missing,
          differs: differs,
        );
      }(),
  ];
}
