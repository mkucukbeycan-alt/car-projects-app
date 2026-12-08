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
