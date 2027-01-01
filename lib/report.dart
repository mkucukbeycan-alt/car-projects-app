// The car's cost report (owner 2026-12-16, design "Cost report design"):
// the car and the total paid first, then what was spent on it since, by
// type, year and month, and per Work done. Read only: everything comes
// from Costs, Work done and Budget; nothing is stored.
import 'package:garage_money/garage_money.dart';

import 'allocation.dart' show jobShares;
import 'calc.dart';
import 'models.dart';
import 'typed_costs.dart' show isTypedCostId;

/// Which costs a report covers: all, one calendar year, or the last 12
/// months up to today.
class ReportPeriod {
  final String year; // '' = not a single year
  final bool last12;
  const ReportPeriod.all() : year = '', last12 = false;
  const ReportPeriod.year(this.year) : last12 = false;
  const ReportPeriod.last12() : year = '', last12 = true;

  bool get isAll => year.isEmpty && !last12;

  String get label => last12
      ? 'Last 12 months'
      : year.isEmpty
      ? 'All time'
      : year;

  /// Whether a record dated [d] (YYYY-MM-DD) falls in the period.
  bool has(String d, String today) {
    if (isAll) return true;
    if (!isDay(d)) return false;
    if (year.isNotEmpty) return d.startsWith(year);
    final t = DateTime.parse(today);
    final from = todayStr(DateTime(t.year - 1, t.month, t.day));
    return d.compareTo(from) > 0 && d.compareTo(today) <= 0;
  }

  @override
  bool operator ==(Object other) =>
      other is ReportPeriod && other.year == year && other.last12 == last12;
  @override
  int get hashCode => Object.hash(year, last12);
}

class CarReport {
  final String currency;
  final ReportPeriod period;
  CarReport(this.currency, this.period);

  /// The car itself (purchase costs) in the period.
  final car = Sum();

  /// Date of the first purchase cost ('' when none is recorded).
  String bought = '';

  /// Car and spending together in the period (for deposit interest).
  final paid = Sum();

  /// Everything else in the period: maintenance and restoration.
  final since = Sum();
  final maint = Sum();
  final resto = Sum();

  /// Spending (purchase left out) by year, over all time: year ->
  /// (maintenance, restoration).
  final byYear = <String, (Sum, Sum)>{};

  /// Spending by month (YYYY-MM) in [monthsYear].
  final byMonth = <String, Sum>{};
  String monthsYear = '';

  /// Maintenance a year since the car was bought (or since the first
  /// cost), in the car's currency; null with less than a month of data.
  double? maintPerYear;

  /// Costs with no date or rate; left out, as in the totals.
  int undated = 0;

  double of(Sum s) => s.inCur(currency);
  double get carValue => of(car);
  double get sinceValue => of(since);
  double get total => carValue + sinceValue;
}

/// The report of [car] over [period]. [costs] are the car's ledger plus
/// garage costs charged to it (as on the Finances page).
CarReport carReport(Car car, List<Cost> costs, Money m, ReportPeriod period) {
  final r = CarReport(car.currency, period);
  final today = m.today;
  final allMaint = Sum();
  var first = '';
  for (final c in costs) {
    if (!isDay(c.tarih)) {
      if (c.tutar != null) r.undated++;
      continue;
    }
    final v = valueOf(c, car, m);
    if (v == null) {
      r.undated++;
      continue;
    }
    if (c.type == CostType.purchase) {
      if (r.bought.isEmpty || c.tarih.compareTo(r.bought) < 0) {
        r.bought = c.tarih;
      }
    } else {
      if (first.isEmpty || c.tarih.compareTo(first) < 0) first = c.tarih;
      final y = r.byYear.putIfAbsent(
        c.tarih.substring(0, 4),
        () => (Sum(), Sum()),
      );
      (c.type == CostType.maintenance ? y.$1 : y.$2).add(v);
      if (c.type == CostType.maintenance) allMaint.add(v);
    }
    if (!period.has(c.tarih, today)) continue;
    r.paid.add(v);
    if (c.type == CostType.purchase) {
      r.car.add(v);
    } else {
      r.since.add(v);
      (c.type == CostType.maintenance ? r.maint : r.resto).add(v);
    }
  }
  // Months: the year picked, else the latest year with spending.
  r.monthsYear = period.year.isNotEmpty
      ? period.year
      : (r.byYear.keys.toList()..sort()).lastOrNull ?? '';
  for (final c in costs) {
    if (c.type == CostType.purchase || !isDay(c.tarih)) continue;
    if (!c.tarih.startsWith(r.monthsYear)) continue;
    final v = valueOf(c, car, m);
    if (v != null) {
      r.byMonth.putIfAbsent(c.tarih.substring(0, 7), Sum.new).add(v);
    }
  }
  final start = r.bought.isNotEmpty ? r.bought : first;
  final days = daysBetween(start, today);
  if (days >= 30) {
    r.maintPerYear = r.of(allMaint) / (days < 365 ? 365 : days) * 365;
  }
  return r;
}

/// Years that have costs or Work done, newest first.
List<String> reportYears(List<Cost> costs, List<Job> jobs) {
  final ys = <String>{
    for (final c in costs)
      if (isDay(c.tarih)) c.tarih.substring(0, 4),
    for (final j in jobs)
      if (isDay(j.tarih)) j.tarih.substring(0, 4),
  };
  return ys.toList()..sort((a, b) => b.compareTo(a));
}

/// One Work done record in the report.
class JobRow {
  final Job job;
  final double total; // car's currency
  final int left; // amounts not in [total] (jobSum)
  JobRow(this.job, this.total, [this.left = 0]);
}

/// Work done of [car] in [period] (by the job's date) with their totals,
/// newest first.
List<JobRow> jobRows(
  Car car,
  List<Job> jobs,
  List<Cost> costs,
  Money m,
  ReportPeriod period,
) {
  final out = [
    for (final j in jobs)
      if (period.isAll || period.has(j.tarih, m.today))
        if (jobSum(j, car, costs, m) case (final t, final left))
          JobRow(j, t, left),
  ];
  out.sort((a, b) => b.job.tarih.compareTo(a.job.tarih));
  return out;
}

/// Spending in [period] that no Work done uses (the part of each cost
/// that no job line takes), purchase left out: (total in the car's
/// currency, the costs with what is left of each in their own currency).
(double, List<(Cost, double)>) notInWorkDone(
  Car car,
  List<Job> jobs,
  List<Cost> costs,
  Money m,
  ReportPeriod period,
) {
  final byId = {for (final c in costs) c.id: c};
  final taken = <String, double>{};
  for (final j in jobs) {
    final s = jobShares(j.data, (id) => (byId[id]?.tutar ?? 0).toDouble());
    s.forEach((id, v) => taken[id] = (taken[id] ?? 0) + v);
  }
  var total = 0.0;
  final list = <(Cost, double)>[];
  for (final c in costs) {
    if (c.type == CostType.purchase || c.tutar == null) continue;
    if (!period.has(c.tarih, m.today) || !isDay(c.tarih)) continue;
    final whole = c.tutar!;
    final left = whole - (taken[c.id] ?? 0);
    if (left <= 0.005) continue;
    final v = valueOf(c, car, m);
    if (v == null) continue;
    total += v.inCur(car.currency) * (whole == 0 ? 1 : left / whole);
    list.add((c, left));
  }
  list.sort((a, b) => b.$1.tarih.compareTo(a.$1.tarih));
  return (total, list);
}

// ---- By system (step 2, owner 2026-12-16: "It can be work done and
// fitted parts. If it somehow misleads we can change the logic.") ----

/// The systems of a Work done record: those of the build lines of the
/// parts it fitted or took off (directly, or through the fitted item's
/// build line).
Set<String> jobSystems(
  Job j,
  Map<String, BuildItem> build,
  Map<String, Item> items,
) => {
  for (final p in j.parts)
    ?(build[p.slot] ?? build[items[p.item]?.slot ?? ''])?.system,
};

/// Where each cost of a car went, by system: cost id -> system -> the
/// fraction of the cost (0..1). Fractions may add up to less than 1; the
/// rest is not sorted.
///
/// 1. Parts bought with the cost and fitted on a build line: each piece's
///    share (its unit cost, or an equal part) goes to that line's system.
/// 2. Otherwise the Work done records that use the cost: each one's share
///    of the cost, split equally over the systems of the parts it fitted
///    or took off.
Map<String, Map<String, double>> costSystems(
  Car car,
  List<Cost> costs,
  List<Job> jobs,
  List<BuildItem> buildLines,
  List<Item> allItems,
) {
  final build = {for (final b in buildLines) b.id: b};
  final items = {for (final i in allItems) i.id: i};
  final jobsById = {for (final j in jobs) j.id: j};
  // Fitted by a Work done: item id -> build line.
  final fittedBy = <String, BuildItem>{};
  for (final j in jobs) {
    for (final p in j.parts) {
      final b = build[p.slot];
      if (p.act == 'fitted' && p.item.isNotEmpty && b != null) {
        fittedBy[p.item] = b;
      }
    }
  }
  final bought = <String, List<Item>>{};
  for (final i in allItems) {
    if (i.costCar == car.id && i.cost.isNotEmpty) {
      bought.putIfAbsent(i.cost, () => []).add(i);
    }
  }
  final out = <String, Map<String, double>>{};
  for (final c in costs) {
    if (c.type == CostType.purchase) continue;
    final whole = (c.tutar ?? 0).toDouble();
    final m = <String, double>{};
    void add(String sys, double f) => m[sys] = (m[sys] ?? 0) + f;
    final pieces = bought[c.id] ?? const <Item>[];
    final withUnit = whole > 0 && pieces.every((i) => i.unitCost != null);
    for (final i in pieces) {
      final b = build[i.slot] ?? fittedBy[i.id];
      if (b == null) continue;
      add(b.system, withUnit ? i.unitCost! / whole : 1 / pieces.length);
    }
    if (m.isEmpty) {
      // A garage part charged to this car by a Work done ('gjob:<job>:…')
      // or an amount typed into one ('job:<job>:…').
      final charged = c.id.startsWith('gjob:') || isTypedCostId(c.id)
          ? c.id.split(':')[1]
          : '';
      for (final j in [
        if (charged.isNotEmpty) ?jobsById[charged],
        if (charged.isEmpty) ...jobs,
      ]) {
        final share = charged.isNotEmpty
            ? 1.0
            : whole == 0
            ? 0.0
            : (jobShares(j.data, (_) => whole)[c.id] ?? 0) / whole;
        if (share <= 0) continue;
        final sys = jobSystems(j, build, items);
        for (final s in sys) {
          add(s, share / sys.length);
        }
      }
    }
    final total = m.values.fold(0.0, (a, b) => a + b);
    if (total > 1) m.updateAll((_, v) => v / total);
    if (m.isNotEmpty) out[c.id] = m;
  }
  return out;
}

/// One cost's part in a system (or not sorted).
class SystemCost {
  final Cost cost;
  final double value; // car's currency
  final double fraction; // of the cost
  SystemCost(this.cost, this.value, this.fraction);
}

class SystemsReport {
  final bySystem = <String, List<SystemCost>>{};
  final notSorted = <SystemCost>[];
  double total = 0;
  double sum(List<SystemCost> l) => l.fold(0.0, (a, b) => a + b.value);
}

/// Spending in [period] (purchase left out) by system; [type] null = both
/// maintenance and restoration.
SystemsReport systemsReport(
  Car car,
  List<Cost> costs,
  Map<String, Map<String, double>> systemsOf,
  Money m,
  ReportPeriod period, {
  CostType? type,
}) {
  final r = SystemsReport();
  for (final c in costs) {
    if (c.type == CostType.purchase) continue;
    if (type != null && c.type != type) continue;
    if (!isDay(c.tarih) || !period.has(c.tarih, m.today)) continue;
    final v = valueOf(c, car, m)?.inCur(car.currency);
    if (v == null) continue;
    r.total += v;
    final sys = systemsOf[c.id] ?? const {};
    var used = 0.0;
    sys.forEach((s, f) {
      used += f;
      r.bySystem.putIfAbsent(s, () => []).add(SystemCost(c, v * f, f));
    });
    if (used < .995) r.notSorted.add(SystemCost(c, v * (1 - used), 1 - used));
  }
  for (final l in [...r.bySystem.values, r.notSorted]) {
    l.sort((a, b) => b.value.compareTo(a.value));
  }
  return r;
}

// ---- Projects and parts money (step 3, owner 2026-12-16: parts at what
// was paid, not fitted shown separately) ----

/// Spending (purchase left out) in [period] by project tag; '' is the
/// rest of the car. Each list is biggest first.
Map<String, List<(Cost, double)>> projectCosts(
  Car car,
  List<Cost> costs,
  Money m,
  ReportPeriod period,
) {
  final out = <String, List<(Cost, double)>>{};
  for (final c in costs) {
    if (c.type == CostType.purchase) continue;
    if (!isDay(c.tarih) || !period.has(c.tarih, m.today)) continue;
    final v = valueOf(c, car, m)?.inCur(car.currency);
    if (v == null) continue;
    out.putIfAbsent(c.project, () => []).add((c, v));
  }
  for (final l in out.values) {
    l.sort((a, b) => b.$2.compareTo(a.$2));
  }
  return out;
}

/// One group of identical parts in the parts money.
class PartMoney {
  final List<Item> items;
  final double value; // car's currency, at the purchase date
  final bool known; // every piece has a purchase it came from
  PartMoney(this.items, this.value, this.known);
  Item get first => items.first;
}

class PartsMoney {
  final fitted = <PartMoney>[];
  final inHand = <PartMoney>[];
  double total(List<PartMoney> l) => l.fold(0.0, (a, b) => a + b.value);
}

/// What one piece cost, in the car's currency at the purchase date: its
/// unit cost, else an equal part of its purchase; null when the purchase
/// is not known (it came with the car, or was added by hand).
double? pieceValue(
  Item i,
  Car car,
  Map<String, Cost> costsById,
  Map<String, GarageCost> gcostsById,
  Map<String, int> piecesOfCost,
  Money m,
) {
  final garage = i.costCar == garageLedger;
  final gc = garage ? gcostsById[i.cost] : null;
  final c = garage ? null : costsById[i.cost];
  final date = c?.tarih ?? gc?.tarih ?? '';
  if (!isDay(date)) return null;
  double? amount;
  var pb = i.pb;
  if (i.unitCost != null) {
    amount = i.unitCost;
  } else {
    final whole = c?.tutar ?? gc?.tutar;
    final n = piecesOfCost[i.cost] ?? 1;
    if (whole != null) amount = whole / n;
    pb = c?.pb ?? gc?.pb ?? pb;
  }
  if (amount == null) return null;
  return m.convert(amount, pb.isEmpty ? 'TL' : pb, car.currency, date);
}

/// The car's parts at what was paid: fitted on the car, and in hand (in
/// stock, taken off, ordered or for sale). Identical pieces are one line.
PartsMoney partsMoney(
  Car car,
  List<Item> allItems,
  List<Cost> costs,
  List<GarageCost> gcosts,
  Money m,
) {
  final costsById = {for (final c in costs) c.id: c};
  final gById = {for (final g in gcosts) g.id: g};
  final pieces = <String, int>{};
  for (final i in allItems) {
    if (i.cost.isNotEmpty) pieces[i.cost] = (pieces[i.cost] ?? 0) + 1;
  }
  final fitted = <String, List<Item>>{};
  final hand = <String, List<Item>>{};
  for (final i in allItems) {
    final mine = i.carId == car.id || (i.carId.isEmpty && i.costCar == car.id);
    if (!mine) continue;
    final key = '${i.name.toLowerCase()}|${i.partNo.toLowerCase()}|${i.cost}';
    if (i.state == 'Fitted') {
      fitted.putIfAbsent(key, () => []).add(i);
    } else if ([...itemStockStates, 'Ordered'].contains(i.state)) {
      hand.putIfAbsent(key, () => []).add(i);
    }
  }
  PartMoney group(List<Item> l) {
    var v = 0.0;
    var known = true;
    for (final i in l) {
      final x = pieceValue(i, car, costsById, gById, pieces, m);
      if (x == null) {
        known = false;
      } else {
        v += x;
      }
    }
    return PartMoney(l, v, known);
  }

  final r = PartsMoney();
  r.fitted.addAll(fitted.values.map(group));
  r.inHand.addAll(hand.values.map(group));
  for (final l in [r.fitted, r.inHand]) {
    l.sort((a, b) => b.value.compareTo(a.value));
  }
  return r;
}
