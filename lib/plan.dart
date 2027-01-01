// What is due: maintenance intervals, garage running costs over time, and
// the asking price with a margin.
import 'package:garage_money/garage_money.dart';

import 'calc.dart';
import 'hdate.dart';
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

/// One time a maintenance item was done: from a Work done record that
/// links to it, or a legacy entry (Excel tick, older app log).
class DoneEntry {
  final String date; // YYYY-MM-DD, YYYY-MM or YYYY
  final int? km;
  final Job? job; // null for a legacy entry
  final String legacy; // the stored legacy entry, '' for a job
  const DoneEntry(this.date, this.km, {this.job, this.legacy = ''});
}

/// The done history of [m], oldest first (ADR-5): the Work done records
/// that link to it, and its legacy entries. Derived, never stored twice:
/// correcting a job's date or km changes it here.
List<DoneEntry> doneHistory(MaintItem m, Iterable<Job> jobs) {
  final out = <DoneEntry>[
    for (final j in jobs)
      if (j.maint.contains(m.id) && isHistDate(j.tarih) && j.tarih.isNotEmpty)
        DoneEntry(j.tarih, j.km, job: j),
    for (final (d, k) in m.entries)
      if (d.isNotEmpty) DoneEntry(d, k, legacy: doneEntry(d, k)),
  ];
  out.sort((a, b) => histSortKey(a.date).compareTo(histSortKey(b.date)));
  return out;
}

enum DueState {
  condition('When needed'),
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
  final String last; // last done, as precise as it is known
  final bool plannedThisYear; // a green cell for this year, not done yet

  /// Work done records linked to the item whose date is not known (audit
  /// BC-01). They are not used for [year] (no date is invented), but the
  /// item may have been done more recently than [last].
  final int undated;

  /// The last service has no km, only an earlier one does: no km is given,
  /// because counting from the earlier one could say overdue too soon.
  final bool kmUnsure;
  const Due(
    this.item,
    this.state,
    this.year, [
    this.km,
    this.last = '',
    this.plannedThisYear = false,
    this.undated = 0,
    this.kmUnsure = false,
  ]);
}

/// Work done records linked to [m] whose date is not known (audit BC-01).
List<Job> undatedDone(MaintItem m, Iterable<Job> jobs) => [
  for (final j in jobs)
    if (j.maint.contains(m.id) &&
        (j.tarih.trim().isEmpty || !isHistDate(j.tarih)))
      j,
];

/// Whether date [a] is surely later than [b]. "2026" and "2026-03" are not:
/// they may be the same service.
bool _surelyAfter(String a, String b) =>
    !a.startsWith(b) && !b.startsWith(a) && a.compareTo(b) > 0;

int _year(String d) => int.parse(d.substring(0, 4));

/// When [m] is next due, counted in years (km needs readings we don't have
/// for every job yet). [today] is YYYY-MM-DD. [jobs] are the car's Work
/// done records; the last one linked to [m] counts. A date known only to
/// the year gives a due year, never a day. Recurring items are never
/// "completed": the next occurrence is always due.
/// The km to suggest when logging a job done on [date] (audit ARC-10):
/// the car's km only for today; for an earlier or unknown date nothing.
int? kmPrefill(String date, String today, int? carKm) =>
    date == today ? carKm : null;

Due dueOf(
  MaintItem m,
  String today, {
  int? carKm,
  Iterable<Job> jobs = const [],
}) {
  final now = _year(today);
  final h = doneHistory(m, jobs);
  final last = h.isEmpty ? null : h.last.date;
  final kmEntry = h.where((e) => e.km != null).lastOrNull;
  final kmUnsure =
      m.km != null &&
      kmEntry != null &&
      h.any((e) => e.km == null && _surelyAfter(e.date, kmEntry.date));
  final lastKm = kmUnsure ? null : kmEntry?.km;
  final planned =
      m.planned.contains(now) && !h.any((e) => e.date.startsWith('$now'));
  final undated = undatedDone(m, jobs).length;
  Due due(DueState s, int? y, [int? k]) =>
      Due(m, s, y, k, last ?? '', planned, undated, kmUnsure);
  if (m.condition) return due(DueState.condition, null);
  // By km, when the car's odometer and the km at the last job are known.
  final kmDue = m.km != null && lastKm != null ? lastKm + m.km! : null;
  if (kmDue != null && carKm != null && carKm >= kmDue) {
    return due(DueState.overdue, null, kmDue);
  }
  if (m.years == null) {
    return due(kmDue == null ? DueState.none : DueState.ok, null, kmDue);
  }
  if (last == null) return due(DueState.unknown, null);
  final y = _year(last) + m.years!;
  final s = y < now
      ? DueState.overdue
      : y == now
      ? DueState.thisYear
      : y == now + 1
      ? DueState.soon
      : DueState.ok;
  return due(s, y, kmDue);
}

/// One cell of the year grid, as in Bakım_Planı.
enum GridCell { none, planned, done, plannedDone }

/// The year grid of [m]: green = planned, ✓ = done (from its history).
GridCell gridCell(MaintItem m, List<DoneEntry> history, int year) {
  final done = history.any((e) => e.date.startsWith('$year'));
  final plan = m.planned.contains(year);
  return done
      ? (plan ? GridCell.plannedDone : GridCell.done)
      : (plan ? GridCell.planned : GridCell.none);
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

/// [charged]: garage cost id -> part charged to cars by shelf uses
/// (lib/shelf.dart); that part counts on the cars, not here.
GarageTotals garageTotals(
  List<GarageCost> list,
  Money m, {
  Map<String, double> charged = const {},
}) {
  final t = GarageTotals();
  final today = m.today;
  const s = MoneySettings(faiz: 0, stopaj: 0);
  for (final c in list) {
    if (c.tutar == null) continue;
    if (!isDay(c.tarih) || (c.until.isNotEmpty && !isDay(c.until))) {
      t.badDates.add(c);
      if (!isDay(c.tarih)) continue;
    }
    final amount = c.monthly
        ? c.tutar!
        : c.tutar! - (charged[c.id] ?? 0).clamp(0, c.tutar!);
    if (amount == 0) continue;
    for (final d in occurrences(c, today)) {
      final v = m.value(d, amount, c.pb, s);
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
