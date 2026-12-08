// Physical inventory (ADR-1, Phase 3): pure rules, no Firestore.
//
// A purchase (a cost) can become one or more physical items. Each item
// keeps a link to the purchase and its share of the price (unit cost).
// That share is information only: totals always come from the costs,
// never from items, so nothing is counted twice.
import 'models.dart';

/// How many pieces a purchase line names: "Mega fuse 175A x2" → 2,
/// "4 adet bijon" → 4, "set of 4" → 4. 1 when it does not say.
int qtyFromText(String s) {
  final t = s.toLowerCase();
  for (final re in [
    RegExp(r'(?:^|\s)x\s*(\d{1,3})\b'),
    RegExp(r'\b(\d{1,3})\s*x(?:\s|$)'),
    RegExp(r'\b(\d{1,3})\s*(?:adet|pcs|pieces|pc|ad\.?)(?:\s|$)'),
    RegExp(r'\bset of (\d{1,3})\b'),
    RegExp(r'\b(\d{1,3})\s*(?:lü|li|lu|lı)\b'),
  ]) {
    final m = re.firstMatch(t);
    final n = int.tryParse(m?.group(1) ?? '');
    if (n != null && n > 1 && n <= 100) return n;
  }
  return 1;
}

/// A purchase line without the count: "Mega fuse 175A x2" → "Mega fuse 175A".
String nameWithoutQty(String s) => s
    .replaceAll(RegExp(r'\s+x\s*\d{1,3}\b', caseSensitive: false), '')
    .replaceAll(
      RegExp(r'\b\d{1,3}\s*(adet|pcs|pieces)\b', caseSensitive: false),
      '',
    )
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// [qty] new items from purchase [c] of car [costCar]: each with the
/// purchase link and an equal share of the price. [carId] '' = workshop.
List<Map<String, dynamic>> itemsFromPurchase(
  Cost c,
  String costCar,
  int qty, {
  required String name,
  String carId = '',
  String state = 'In stock',
  String location = '',
  required String today,
}) {
  final share = c.tutar == null || qty < 1
      ? null
      : (c.tutar! / qty * 100).round() / 100;
  return [
    for (var i = 1; i <= qty; i++)
      {
        'name': qty > 1 ? '$name #$i' : name,
        'carId': carId,
        'state': state,
        'location': location,
        'costCar': costCar,
        'cost': c.id,
        'unitCost': ?share,
        'pb': c.pb,
        'src': 'purchase',
        'createdAt': today,
      },
  ];
}

/// "car/cost" for a purchase, to count the items linked to it.
String purchaseKey(String car, String cost) => '$car/$cost';

/// Items linked to each purchase.
Map<String, List<Item>> itemsByPurchase(Iterable<Item> items) {
  final out = <String, List<Item>>{};
  for (final i in items) {
    if (i.cost.isEmpty) continue;
    out.putIfAbsent(purchaseKey(i.costCar, i.cost), () => []).add(i);
    // Moved to the garage at sale: still made from the car's purchase.
    final car = '${i.xfer['car'] ?? ''}', cost = '${i.xfer['cost'] ?? ''}';
    if (car.isNotEmpty && cost.isNotEmpty) {
      out.putIfAbsent(purchaseKey(car, cost), () => []).add(i);
    }
  }
  return out;
}

/// What the shelf kind of a purchase probably is: "Quik Wax" → Cleaner.
String shelfKindOf(String item) {
  final t = item.toLowerCase();
  if (RegExp(r'wax|cila|polish|clean|temizl|shampoo|şampuan|cleaner|dressing')
      .hasMatch(t)) {
    return 'Cleaner';
  }
  if (RegExp(r'primer|astar').hasMatch(t)) return 'Primer';
  if (RegExp(r'paint|boya|lacquer|vernik|clear coat').hasMatch(t)) {
    return 'Paint';
  }
  if (RegExp(r'glue|yapıştırıcı|adhesive|silicone|silikon|sealant')
      .hasMatch(t)) {
    return 'Adhesive';
  }
  if (RegExp(r'oil|yağ|fluid|antifreeze|antifriz|coolant|brake fluid|hidrolik')
      .hasMatch(t)) {
    return 'Fluid';
  }
  if (RegExp(r'tool|wrench|anahtar|socket|lokma|pense|pliers|jack|kriko')
      .hasMatch(t)) {
    return 'Tool';
  }
  return 'Consumable';
}

/// Purchases with no item linked, not used by a Work done record and not
/// marked as "not a part": what is left to sort. The car purchase itself
/// never counts. A cost a Work done line links to is sorted (R3).
List<(String, Cost)> unlinkedPurchases(
  Map<String, List<Cost>> costsByCar,
  Iterable<Item> items, {
  Map<String, List<Job>> jobsByCar = const {},
}) {
  final linked = itemsByPurchase(items);
  final inJobs = <String>{
    for (final MapEntry(key: car, value: jobs) in jobsByCar.entries)
      for (final j in jobs)
        for (final l in j.lines)
          for (final id in l.costIds) purchaseKey(car, id),
  };
  return [
    for (final MapEntry(key: car, value: costs) in costsByCar.entries)
      for (final c in costs)
        if (c.type != CostType.purchase &&
            c.inv.isEmpty && // 'none' = not a part, 'shelf' = shelf item
            c.tutar != null &&
            !linked.containsKey(purchaseKey(car, c.id)) &&
            !inJobs.contains(purchaseKey(car, c.id)))
          (car, c),
  ];
}

/// The item a spare part of the old list becomes, with the same id.
Map<String, dynamic> spareToItem(SparePart p, String today) => {
  'name': p.name,
  'partNo': p.partNo,
  'carId': p.carId,
  'state': switch (p.status) {
    'Fitted' => 'Fitted',
    'For sale' => 'For sale',
    'Sold' => 'Sold',
    _ => 'In stock', // In stock, Set aside
  },
  'location': p.place,
  'note': [
    if (p.status == 'Set aside') 'Set aside for this car.',
    p.note,
  ].where((x) => x.isNotEmpty).join(' '),
  'src': 'spare part',
  'createdAt': today,
};

/// Spare parts of the old list that are not in the inventory yet.
List<SparePart> sparesNotCopied(
  Iterable<SparePart> parts,
  Iterable<Item> items,
) {
  final have = {for (final i in items) i.id};
  return [
    for (final p in parts)
      if (!have.contains(p.id)) p,
  ];
}

/// Identical pieces (v0.24.5, owner 2026-12-08): same purchase, name, part
/// number and brand. Each piece stays its own record (its own history);
/// lists only show them as one line with a count.
String itemGroupKey(Item i) => [
  i.cost.isEmpty ? '' : i.costCar,
  i.cost,
  i.name.trim().toLowerCase(),
  i.partNo.trim().toLowerCase(),
  i.brand.trim().toLowerCase(),
].join('|');

/// [items] in groups of identical pieces, in first-seen order.
List<List<Item>> groupItems(Iterable<Item> items) {
  final out = <String, List<Item>>{};
  for (final i in items) {
    out.putIfAbsent(itemGroupKey(i), () => []).add(i);
  }
  return out.values.toList();
}

/// "9 in stock · 1 fitted": pieces of a group by state, in state order.
String groupCounts(Iterable<Item> pieces) {
  final n = <String, int>{};
  for (final i in pieces) {
    n[i.state] = (n[i.state] ?? 0) + 1;
  }
  return [
    for (final s in itemStates)
      if (n[s] != null) '${n[s]} ${s.toLowerCase()}',
  ].join(' · ');
}
