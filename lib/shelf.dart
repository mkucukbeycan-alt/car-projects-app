// Shelf items in use (v0.24.4, owner 2026-12-08): uses on cars, used up,
// and the optional charge of a garage cost to a car. The money is decided
// at purchase (a car's ledger or the garage costs); a charge moves part of
// a GARAGE cost onto one car, counted once: the car's totals add it at the
// garage cost's own date and the garage totals leave it out. Charges of
// one garage cost may not add up to more than the cost.
import 'allocation.dart';
import 'models.dart';

/// Garage cost id -> what shelf uses charge to cars.
Map<String, double> chargesByGarageCost(Iterable<ShelfItem> shelf) {
  final out = <String, double>{};
  for (final x in shelf) {
    if (!x.garageBought) continue;
    final c = x.charged;
    if (c > 0) out[x.cost] = cents((out[x.cost] ?? 0) + c);
  }
  return out;
}

/// The charges to car [car] as ledger-like costs, for the car's totals
/// only (never saved): dated on the garage cost's day, in its currency.
List<Cost> chargedCostsOf(
  String car,
  Iterable<ShelfItem> shelf,
  Iterable<GarageCost> gcosts,
) {
  final byId = {for (final g in gcosts) g.id: g};
  return [
    for (final x in shelf)
      if (x.garageBought && byId[x.cost] != null)
        for (final u in x.uses)
          if (u.car == car && (u.charge ?? 0) > 0)
            Cost('shelf:${x.id}:${u.id}', {
              'item': 'From the shelf: ${x.name}',
              'tutar': u.charge,
              'pb': byId[x.cost]!.pb,
              'tarih': byId[x.cost]!.tarih,
              'type': u.type.key,
              'inv': 'none',
            }),
  ];
}

/// What is still free to charge of garage cost [g], leaving out use
/// [exceptUse] of shelf item [item] (the one being edited).
double chargeLeft(
  GarageCost g,
  Iterable<ShelfItem> shelf, {
  String item = '',
  String exceptUse = '',
}) {
  var taken = 0.0;
  for (final x in shelf) {
    if (!x.garageBought || x.cost != g.id) continue;
    for (final u in x.uses) {
      if (x.id == item && u.id == exceptUse) continue;
      taken += u.charge ?? 0;
    }
  }
  return leftOf(g.tutar ?? 0, taken);
}

// Garage-cost parts (Stage 3, owner 2026-12-08 10:29Z/10:32Z): a part not
// bought for one car stays a garage cost; a Work done line can carry a
// piece's share of it with the cost id '@garage:<garage cost id>'. Those
// shares move onto the job's car like shelf charges and come off the
// garage totals, counted once against the one garage cost (board doc 35).
const garagePrefix = '@garage:';
String garageCostId(String gid) => '$garagePrefix$gid';
bool isGarageCostId(String id) => id.startsWith(garagePrefix);
String garageIdOf(String id) => id.substring(garagePrefix.length);

/// One-off garage costs as cost-like records under their '@garage:' ids,
/// so job lines can share them out. Never saved; monthly costs are rent
/// and the like, never parts, so they are left out.
List<Cost> garageCostsAsCosts(Iterable<GarageCost> g) => [
  for (final x in g)
    if (!x.monthly)
      Cost(garageCostId(x.id), {
        'item': x.item.isEmpty ? x.kind : x.item,
        'tutar': x.tutar,
        'pb': x.pb,
        'tarih': x.tarih,
        'inv': 'none',
        'garage': true,
      }),
];

/// Garage cost id -> what Work done lines of every car take of it.
Map<String, double> jobSharesByGarageCost(
  Map<String, List<Job>> jobsByCar,
  Iterable<GarageCost> gcosts,
) {
  final out = <String, double>{};
  for (final g in gcosts) {
    final key = garageCostId(g.id);
    var sum = 0.0;
    for (final js in jobsByCar.values) {
      for (final j in js) {
        sum += jobShare(j.data, key, (g.tutar ?? 0).toDouble());
      }
    }
    if (sum > 0) out[g.id] = cents(sum);
  }
  return out;
}

/// The garage shares carried by car [car]'s Work done, as ledger-like
/// costs for the car's totals only: dated on the garage cost's own day.
List<Cost> garageJobCostsOf(
  String car,
  Iterable<Job> jobs,
  Iterable<GarageCost> gcosts,
) {
  final out = <Cost>[];
  for (final g in gcosts) {
    final key = garageCostId(g.id);
    for (final j in jobs) {
      final v = jobShare(j.data, key, (g.tutar ?? 0).toDouble());
      if (v <= 0) continue;
      out.add(
        Cost('gjob:${j.id}:${g.id}', {
          'item': 'From the garage: ${g.item.isEmpty ? g.kind : g.item}',
          'tutar': cents(v),
          'pb': g.pb,
          'tarih': g.tarih,
          'inv': 'none',
        }),
      );
    }
  }
  return out;
}

/// What is still free of garage cost [g]: shelf charges and job shares
/// together, leaving out [exceptJob] (a job id) and use [exceptUse] of
/// shelf item [item].
double garageLeft(
  GarageCost g,
  Iterable<ShelfItem> shelf,
  Map<String, List<Job>> jobsByCar, {
  String item = '',
  String exceptUse = '',
  String exceptJob = '',
}) {
  final whole = (g.tutar ?? 0).toDouble();
  var taken = whole - chargeLeft(g, shelf, item: item, exceptUse: exceptUse);
  final key = garageCostId(g.id);
  for (final js in jobsByCar.values) {
    for (final j in js) {
      if (j.id == exceptJob) continue;
      taken += jobShare(j.data, key, whole);
    }
  }
  return leftOf(whole, taken);
}

/// Garage cost id -> everything moved onto cars: shelf charges plus Work
/// done shares (for the garage totals and the cost editor's lower limit).
Map<String, double> garageUsedByCost(
  Iterable<ShelfItem> shelf,
  Map<String, List<Job>> jobsByCar,
  Iterable<GarageCost> gcosts,
) {
  final out = chargesByGarageCost(shelf);
  jobSharesByGarageCost(jobsByCar, gcosts).forEach((k, v) {
    out[k] = cents((out[k] ?? 0) + v);
  });
  return out;
}

/// Part costs moved from car [car] to the garage when it was sold, as
/// negative ledger-like costs for the car's totals only (never saved):
/// dated and typed like the purchase, so the car's spending drops by the
/// part's share exactly (owner 2026-12-08).
List<Cost> movedOutOf(
  String car,
  Iterable<GarageCost> gcosts,
  Iterable<Cost> costs,
) {
  final byId = {for (final c in costs) c.id: c};
  return [
    for (final g in gcosts)
      if (g.fromCar == car && g.tutar != null)
        Cost('moved:${g.id}', {
          'item': 'Moved to the garage: ${g.item}',
          'tutar': -g.tutar!,
          'pb': g.pb,
          'tarih': g.tarih,
          'type': byId['${g.from['cost']}']?.type.key,
          'project': byId['${g.from['cost']}']?.project ?? '',
          'inv': 'none',
        }),
  ];
}
