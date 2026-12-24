// Parts in Work done (Stage 3, R4; proposal §2.4, §2.6, §8). A Work done
// record lists the parts it fitted or removed (`Job.parts`, each with a
// stable key `e`). Saving the record appends events to each part's
// history (lib/part_history.dart) and carries the piece's share of its
// purchase on a job line (`part: e`), through the R3 allocation.
//
// Money rules (owner 2026-12-08, board doc 35):
// - a piece carries its share ONCE: `Item.alloc` names the Work done that
//   took it, set on the first fit from a purchase. A refit elsewhere is a
//   technical event only, with no share;
// - a piece of a car-ledger purchase fitted to ANOTHER car keeps its money
//   with the car that bought it (no line);
// - a piece of a GARAGE purchase moves its share onto the car (cost id
//   '@garage:<id>'), the rest stays a garage cost;
// - pieces are stored to the cent and the LAST piece of a purchase takes
//   the remainder, so the pieces add up exactly to the cost.
import 'allocation.dart';
import 'inventory.dart' show naturalCompare;
import 'models.dart';
import 'shelf.dart';

/// The parts of job data as stored.
List<JobPart> partsOf(Map<String, dynamic>? job) => [
  for (final p in (job?['parts'] as List?) ?? const [])
    if (p is Map) JobPart(Map<String, dynamic>.from(p)),
];

/// The cost id a piece's share goes under on a job of [car]: its ledger
/// cost when bought for [car], `@garage:id` when bought as a garage
/// cost, '' when it has no purchase or was bought for another car. A
/// piece with no stored share still has one (owner 2026-12-21: Mustang
/// parts made from a purchase showed no cost): see [pieceShare].
String partCostId(Item i, String car) {
  if (i.cost.isEmpty) return '';
  if (i.costCar == garageLedger) return garageCostId(i.cost);
  return i.costCar == car ? i.cost : '';
}

/// What piece [i] carries of its purchase of amount [whole]: its unit
/// cost to the cent; the last piece (by id) of a purchase whose pieces
/// add up to the cost takes the remainder.
///
/// A piece with no stored unit cost takes an equal share of the purchase
/// with the other pieces of it (the last by id takes the remainder), the
/// same way the cost report values it.
double pieceShare(Item i, Iterable<Item> all, double whole) {
  if (i.unitCost == null) {
    final pieces = [
      for (final x in all)
        if (x.costCar == i.costCar && x.cost == i.cost) x,
    ]..sort((a, b) => a.id.compareTo(b.id));
    final n = pieces.any((x) => x.id == i.id)
        ? pieces.length
        : pieces.length + 1;
    final each = cents(whole / n);
    if (pieces.isEmpty || pieces.last.id != i.id) return each;
    final r = cents(whole - each * (n - 1));
    return r < 0 ? 0 : r;
  }
  final own = cents(i.unitCost ?? 0);
  final sib = [
    for (final x in all)
      if (x.costCar == i.costCar && x.cost == i.cost && x.unitCost != null) x,
  ]..sort((a, b) => a.id.compareTo(b.id));
  if (sib.isEmpty || sib.last.id != i.id) return own;
  final sum = sib.fold(0.0, (s, x) => s + (x.unitCost ?? 0));
  if ((sum - whole).abs() > allocTolerance * sib.length) return own;
  var others = 0.0;
  for (final x in sib) {
    if (x.id != i.id) others += cents(x.unitCost ?? 0);
  }
  final r = cents(whole - others);
  return r < 0 ? 0 : r;
}

/// Job data [data] of [car] (record [jobId]) with the piece-share lines
/// brought in step with its fitted parts: one line per fitted piece that
/// carries its purchase share here, none for any other. Lines typed by
/// hand are never touched. [whole] gives a cost's amount by cost id.
Map<String, dynamic> withPartLines(
  Map<String, dynamic> data, {
  required String car,
  required String jobId,
  required Map<String, Item> items,
  required double Function(String costId) whole,
  double Function(String costId)? takenElsewhere,
}) {
  final parts = partsOf(data);
  final lines = [
    for (final l in (data['lines'] as List?) ?? const [])
      if (l is Map) Map<String, dynamic>.from(l),
  ];
  final byPart = {
    for (final l in lines)
      if ('${l['part'] ?? ''}'.isNotEmpty) '${l['part']}': l,
  };
  final out = <Map<String, dynamic>>[
    for (final l in lines)
      if ('${l['part'] ?? ''}'.isEmpty) l,
  ];
  // Purchases this record already links by hand (owner 2026-12-21: the
  // part and its own cost added to one Work done must count once). The
  // hand line carries the money; the fitted piece adds no share.
  final byHand = {for (final l in out) ...handCostIds(l)};
  // What the pieces of this record already take of each purchase: two
  // pieces that each fit alone may not fit together.
  final held = <String, double>{};
  for (final p in parts) {
    if (!p.fitted || p.item.isEmpty) continue;
    final i = items[p.item];
    if (i == null) continue;
    final cid = partCostId(i, car);
    // Already carried by another Work done: a refit, no new share.
    if (cid.isEmpty || (i.alloc.isNotEmpty && i.alloc != jobId)) continue;
    if (byHand.contains(cid)) continue;
    final old = byPart[p.e];
    final share =
        old != null && (old['costIds'] as List?)?.contains(cid) == true
        ? ((old['shares'] as Map?)?[cid] as num?)?.toDouble() ??
              pieceShare(i, items.values, whole(cid))
        : pieceShare(i, items.values, whole(cid));
    // A purchase with no amount: nothing to carry.
    if (old == null && share <= 0) continue;
    // The purchase is already counted on other Work done (e.g. linked by
    // hand before Stage 3): no second share; it is never counted twice.
    if (old == null &&
        takenElsewhere != null &&
        !fits(whole(cid), takenElsewhere(cid) + (held[cid] ?? 0), share)) {
      continue;
    }
    held[cid] = (held[cid] ?? 0) + share;
    out.add({
      'item': old?['item'] ?? 'Part: ${i.name}',
      'pb': i.pb.isEmpty ? (old?['pb'] ?? 'TL') : i.pb,
      'costIds': [cid],
      'shares': {cid: share},
      'part': p.e,
    });
  }
  return {...data, 'lines': out};
}

/// The cost ids a hand-made line (a stored line map) links.
List<String> handCostIds(Map l) => '${l['part'] ?? ''}'.isNotEmpty
    ? const []
    : [for (final x in (l['costIds'] as List?) ?? const []) '$x'];

/// Fitted parts of [parts] whose purchase (as [car]'s cost id) is also
/// linked by hand in [costIds]: (part key, item, cost id).
List<(String, Item, String)> partsCoveredByHand(
  Iterable<JobPart> parts,
  Map<String, Item> items,
  String car,
  Set<String> costIds,
) => [
  for (final p in parts)
    if (p.fitted)
      if (items[p.item] case final i?)
        if (costIds.contains(partCostId(i, car))) (p.e, i, partCostId(i, car)),
];

/// Of parts [ids], those in hand for [car] (in stock, removed or for
/// sale, not fitted, in the workshop or kept for [car]).
List<Item> partsInHand(
  Iterable<String> ids,
  Map<String, Item> items,
  String car,
) => [
  for (final id in {...ids})
    if (items[id] case final i?)
      if (!i.fitted &&
          itemStockStates.contains(i.state) &&
          (i.carId.isEmpty || i.carId == car))
        i,
];

/// The parts linked to wishlist item [w] that are in hand for [car]:
/// recording [w] as Work done can fit them (owner 2026-12-21: "parts are
/// there, only labour is waiting").
List<Item> wishPartsInHand(WishItem w, Map<String, Item> items, String car) =>
    partsInHand([for (final n in w.needs) ...n.items], items, car);

/// What linked parts [parts] hold of their purchases for a planned job of
/// [car], as Work done line maps (one per piece, share of its purchase).
/// A piece whose purchase is already in [linked] (cost ids linked by hand
/// on the same item) is left out, so the money is counted once. So is a
/// piece whose share no longer fits in its purchase next to what Work
/// done records already take of it ([taken], by cost id): it is listed in
/// [WishPartMoney.paidElsewhere] (owner 2026-12-21: door handles linked
/// to a wishlist item while their purchase is a cost line of the Work
/// done "Interior door panel refurbishment").
WishPartMoney partShareLines(
  Iterable<Item> parts,
  Map<String, Item> items,
  String car,
  double Function(String costId) whole, {
  Set<String> linked = const {},
  double Function(String costId)? taken,
}) {
  final lines = <Map<String, dynamic>>[];
  final elsewhere = <Item>[];
  final held = <String, double>{};
  for (final i in parts) {
    final cid = partCostId(i, car);
    if (cid.isEmpty || linked.contains(cid)) continue;
    final share = pieceShare(i, items.values, whole(cid));
    if (share <= 0) continue;
    final others = (taken?.call(cid) ?? 0) + (held[cid] ?? 0);
    if (taken != null && !fits(whole(cid), others, share)) {
      elsewhere.add(i);
      continue;
    }
    held[cid] = (held[cid] ?? 0) + share;
    lines.add({
      'item': 'Part: ${i.name}',
      'pb': i.pb,
      'costIds': [cid],
      'shares': {cid: share},
    });
  }
  return WishPartMoney(lines, elsewhere);
}

/// [partShareLines]: the share lines, and the parts already paid for by
/// Work done records.
class WishPartMoney {
  final List<Map<String, dynamic>> lines;
  final List<Item> paidElsewhere;
  const WishPartMoney(this.lines, this.paidElsewhere);
}

/// Work done records (car id, record) whose cost lines link the purchase
/// of [i] while [i] is not among their parts (owner 2026-12-21: a
/// bushing "In stock" whose purchase is already in the Work done that
/// fitted it).
List<(String, Job)> jobsPayingFor(Item i, Map<String, List<Job>> jobs) => [
  for (final e in jobs.entries)
    if (partCostId(i, e.key) case final cid when cid.isNotEmpty)
      for (final j in e.value)
        if (!j.parts.any((p) => p.item == i.id) &&
            j.lines.any((l) => l.part.isEmpty && l.costIds.contains(cid)))
          (e.key, j),
];

/// The pieces of [i]'s purchase (with [i]) that are in hand and in no
/// Work done yet, by name.
List<Item> handPiecesOfPurchase(
  Item i,
  Iterable<Item> items,
  Map<String, List<Job>> jobs,
) {
  final inJob = {
    for (final l in jobs.values)
      for (final j in l)
        for (final p in j.parts) p.item,
  };
  return [
    for (final x in items)
      if (x.id == i.id ||
          (i.cost.isNotEmpty &&
              x.cost == i.cost &&
              x.costCar == i.costCar &&
              !x.fitted &&
              itemStockStates.contains(x.state) &&
              !inJob.contains(x.id)))
        x,
  ]..sort((a, b) => naturalCompare(a.name, b.name));
}

/// A fresh key for a new part entry of a job.
String nextPartKey(Iterable<JobPart> parts) {
  var n = 1;
  final used = {for (final p in parts) p.e};
  while (used.contains('p$n')) {
    n++;
  }
  return 'p$n';
}

/// The build sheet fate a removed part's position takes when nothing is
/// fitted in its place by the same Work done.
String buildFateOf(String fate) => switch (fate) {
  'sold' => 'Sold',
  'discarded' => 'Gone',
  _ => 'Keep as spare',
};

/// How a Work done changes its part entries: entries that stay as they
/// were (same piece, position, fate and job date) are left alone; every
/// other old entry is reversed and every other new one applied.
({List<JobPart> reverse, List<JobPart> apply}) partsDiff(
  List<JobPart> before,
  List<JobPart> after, {
  required String dateBefore,
  required String dateAfter,
}) {
  final old = {for (final p in before) p.e: p};
  final keep = <String>{
    for (final p in after)
      if (dateBefore == dateAfter && (old[p.e]?.sameAs(p) ?? false)) p.e,
  };
  return (
    reverse: [
      for (final p in before)
        if (!keep.contains(p.e)) p,
    ],
    apply: [
      for (final p in after)
        if (!keep.contains(p.e)) p,
    ],
  );
}
