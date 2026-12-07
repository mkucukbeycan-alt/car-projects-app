// What is due: maintenance intervals, garage running costs over time, and
// the asking price with a margin.
import 'package:garage_money/garage_money.dart';

import 'calc.dart';
import 'models.dart';

/// Reads an interval as people write it: "Yılda 1", "2 Yılda 1",
/// "8 Yılda 1 / 90.000 km", "Every 2 years", "10.000 km". Returns
/// (years, km); either may be null.
(int?, int?) parseInterval(String text) {
  final t = text.toLowerCase();
  int? years;
  var m = RegExp(r'(\d+)\s*y[ıi]lda\s*1').firstMatch(t);
  if (m != null) {
    years = int.parse(m[1]!);
  } else if (RegExp(r'y[ıi]lda\s*1|yearly|every year|annual').hasMatch(t)) {
    years = 1;
  } else {
    m = RegExp(r'(\d+)\s*(years?|yıl|yil)').firstMatch(t);
    if (m != null) years = int.parse(m[1]!);
  }
  int? km;
  // The first km figure; "50.000 - 75.000 km" gives 50000.
  final k = RegExp(r'(\d{1,3}(?:[.,]\d{3})+|\d{4,})(?=[^%]*km)').firstMatch(t);
  if (k != null) km = int.parse(k[1]!.replaceAll(RegExp(r'[.,]'), ''));
  return (years, km);
}

enum DueState {
  overdue('Overdue'),
  thisYear('Due this year'),
  soon('Due next year'),
  ok('Done, not due yet'),
  unknown('Never logged'),
  none('No interval');

  final String label;
  const DueState(this.label);
}

class Due {
  final MaintItem item;
  final DueState state;
  final int? year; // year it is next due, when known
  final int? km; // odometer reading it is next due at, when known
  const Due(this.item, this.state, this.year, [this.km]);
}

int _year(String d) => int.parse(d.substring(0, 4));

/// When [m] is next due, counted in years (km needs readings we don't have
/// for every job yet). [today] is YYYY-MM-DD.
Due dueOf(MaintItem m, String today, {int? carKm}) {
  final now = _year(today);
  // By km, when the car's odometer and the km at the last job are known.
  final kmDue = m.km != null && m.lastKm != null ? m.lastKm! + m.km! : null;
  if (kmDue != null && carKm != null && carKm >= kmDue) {
    return Due(m, DueState.overdue, null, kmDue);
  }
  if (m.years == null) {
    return Due(m, kmDue == null ? DueState.none : DueState.ok, null, kmDue);
  }
  final last = m.lastDone;
  if (last == null) return Due(m, DueState.unknown, null);
  final y = _year(last) + m.years!;
  final s = y < now
      ? DueState.overdue
      : y == now
      ? DueState.thisYear
      : y == now + 1
      ? DueState.soon
      : DueState.ok;
  return Due(m, s, y, kmDue);
}

/// The dates a garage cost falls on up to [today]: once, or every month.
List<String> occurrences(GarageCost c, String today) {
  if (!isDay(c.tarih)) return const []; // garageTotals lists these apart
  if (!c.monthly) return c.tarih.compareTo(today) <= 0 ? [c.tarih] : const [];
  final start = DateTime.parse(c.tarih);
  // An "until" that is not a valid date is ignored: the cost repeats to today.
  final endS = isDay(c.until) && c.until.compareTo(today) < 0 ? c.until : today;
  final end = DateTime.parse(endS);
  final out = <String>[];
  for (var i = 0; i < 600; i++) {
    final y = start.year + (start.month - 1 + i) ~/ 12;
    final mo = (start.month - 1 + i) % 12 + 1;
    final lastDay = DateTime(y, mo + 1, 0).day;
    final d = DateTime(y, mo, start.day > lastDay ? lastDay : start.day);
    if (d.isAfter(end)) break;
    out.add(todayStr(d));
  }
  return out;
}

class GarageTotals {
  final all = Sum();
  final thisYear = Sum();
  final thisMonth = Sum();
  final byKind = <String, Sum>{};

  /// Costs with an amount whose date is missing or not a valid date; left
  /// out of the sums and listed so they can be fixed (DEF-02).
  final badDates = <GarageCost>[];
}

GarageTotals garageTotals(List<GarageCost> list, Money m) {
  final t = GarageTotals();
  final today = m.today;
  const s = MoneySettings(faiz: 0, stopaj: 0);
  for (final c in list) {
    if (c.tutar == null) continue;
    if (!isDay(c.tarih) || (c.until.isNotEmpty && !isDay(c.until))) {
      t.badDates.add(c);
      if (!isDay(c.tarih)) continue;
    }
    for (final d in occurrences(c, today)) {
      final v = m.value(d, c.tutar!, c.pb, s);
      t.all.add(v);
      t.byKind.putIfAbsent(c.kind, Sum.new).add(v);
      if (d.substring(0, 4) == today.substring(0, 4)) t.thisYear.add(v);
      if (d.substring(0, 7) == today.substring(0, 7)) t.thisMonth.add(v);
    }
  }
  return t;
}

/// Asking price at the car's margin, as in the Mustang sheet: (spent + what
/// the open budget lines still need) × (1 + margin), in the car's currency.
/// [without] leaves one project out, e.g. the price without the V8 work.
double? askingPrice(Car car, CarTotals t, {String? without}) {
  final m = car.margin;
  if (m == null) return null;
  var base = t.projected;
  if (without != null) base -= t.of(t.byProject[without]);
  return base * (1 + m);
}

/// The same price on the TL basis: TL paid plus deposit interest.
double? askingPriceTl(Car car, CarTotals t, Money money, {String? without}) {
  final m = car.margin;
  final cur = money.current;
  if (m == null || cur == null) return null;
  var base =
      t.all.tlWithInterest +
      (car.currency == 'EUR' ? t.budgetLeft * cur.eur : t.budgetLeft * cur.usd);
  if (without != null) base -= t.byProject[without]?.tlWithInterest ?? 0;
  return base * (1 + m);
}
