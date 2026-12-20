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
      // Matched by hand to a part the owner already recorded: done.
      if (!have.contains(p.id) && !have.contains(p.copiedTo)) p,
  ];
}

/// A piece's name without the number Make parts gives it:
/// "Door panel clips #40" → "Door panel clips".
String pieceBase(String name) =>
    name.replaceFirst(RegExp(r'\s*#\d+\s*$'), '').trim();

/// The name a group of identical pieces is shown under: one piece keeps
/// its own name, several show the shared name without "#n".
String groupName(List<Item> pieces) =>
    pieces.length == 1 ? pieces.single.name : pieceBase(pieces.first.name);

/// Text order with numbers by value: "#5" before "#40", "#49" before "#50".
int naturalCompare(String a, String b) {
  final re = RegExp(r'\d+|\D+');
  final x = re.allMatches(a.toLowerCase()).map((m) => m[0]!).toList();
  final y = re.allMatches(b.toLowerCase()).map((m) => m[0]!).toList();
  for (var k = 0; k < x.length && k < y.length; k++) {
    final n = int.tryParse(x[k]), m = int.tryParse(y[k]);
    final c = n != null && m != null
        ? (n != m ? n.compareTo(m) : x[k].length.compareTo(y[k].length))
        : x[k].compareTo(y[k]);
    if (c != 0) return c;
  }
  return x.length.compareTo(y.length);
}

/// Identical pieces (v0.24.5, owner 2026-12-08): same name, part number
/// and brand. Each piece stays its own record (its own history and its own
/// purchase share); lists only show them as one line with a count. The "#n"
/// Make parts adds to each piece's name does not split a group (v0.31.1),
/// and neither does buying the same part twice (v0.31.2, owner 2026-12-15).
String itemGroupKey(Item i) => [
  pieceBase(i.name).toLowerCase(),
  i.partNo.trim().toLowerCase(),
  i.brand.trim().toLowerCase(),
].join('|');

/// [items] in groups of identical pieces, in first-seen order.
List<List<Item>> groupItems(Iterable<Item> items) {
  final out = <String, List<Item>>{};
  for (final i in items) {
    out.putIfAbsent(itemGroupKey(i), () => []).add(i);
  }
  // Pieces in number order, so "take one" takes the lowest number first.
  return [
    for (final g in out.values)
      g..sort((a, b) => naturalCompare(a.name, b.name)),
  ];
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

/// Purchases recorded both as an inventory part and as a shelf item (owner
/// 2026-12-15: the Porsche headlight removal tool was a part on the car
/// and a tool on the shelf, both from one purchase). One physical
/// thing should be one record: each pair is shown for the owner to keep
/// one side.
List<(Item, ShelfItem)> partShelfTwins(
  Iterable<Item> items,
  Iterable<ShelfItem> shelf,
) {
  final byBuy = <String, List<ShelfItem>>{};
  for (final x in shelf) {
    if (x.cost.isEmpty) continue;
    byBuy.putIfAbsent(purchaseKey(x.costCar, x.cost), () => []).add(x);
  }
  return [
    for (final i in items)
      if (i.cost.isNotEmpty)
        for (final x
            in byBuy[purchaseKey(i.costCar, i.cost)] ?? const <ShelfItem>[])
          (i, x),
  ];
}

/// Where one physical part is linked (owner 2026-12-20: "filter parts
/// which are not linked anywhere, otherwise it is hard to find blank
/// parts"): the part lines it is filed under, the Work done records that
/// fitted or took it off, the wishlist items that need it, and whether it
/// is fitted (to a car or onto an engine or other part).
class ItemLinks {
  final List<(String, BuildItem)> lines; // (car id, line)
  final List<(String, Job)> jobs; // (car id, Work done)
  final List<(String, WishItem)> wishes; // (car id, wishlist item)
  final bool fitted;
  const ItemLinks(this.lines, this.jobs, this.wishes, {this.fitted = false});

  bool get none => lines.isEmpty && jobs.isEmpty && wishes.isEmpty && !fitted;
}

/// The links of [i], from every car's part lines, Work done and wishlist.
ItemLinks linksOf(
  Item i, {
  required Map<String, List<BuildItem>> build,
  required Map<String, List<Job>> jobs,
  required Map<String, List<WishItem>> wish,
}) => ItemLinks(
  [
    for (final e in build.entries)
      for (final b in e.value)
        if (b.items.contains(i.id) || (i.fitted && i.slot == b.id)) (e.key, b),
  ],
  [
    for (final e in jobs.entries)
      for (final j in e.value)
        if (j.parts.any((p) => p.item == i.id)) (e.key, j),
  ],
  [
    for (final e in wish.entries)
      for (final w in e.value)
        if (!w.merged && w.needs.any((n) => n.items.contains(i.id))) (e.key, w),
  ],
  fitted: i.fitted,
);

/// Parts that are still yours (not sold, scrapped or lost) and linked
/// nowhere: on no part line, in no Work done, on no wishlist item and not
/// fitted.
List<Item> unlinkedItems(
  Iterable<Item> items, {
  required Map<String, List<BuildItem>> build,
  required Map<String, List<Job>> jobs,
  required Map<String, List<WishItem>> wish,
}) {
  final onLine = {
    for (final l in build.values)
      for (final b in l) ...b.items,
  };
  final inJob = {
    for (final l in jobs.values)
      for (final j in l)
        for (final p in j.parts) p.item,
  };
  final inWish = {
    for (final l in wish.values)
      for (final w in l)
        if (!w.merged)
          for (final n in w.needs) ...n.items,
  };
  return [
    for (final i in items)
      if (!i.fitted &&
          !const ['Sold', 'Scrapped', 'Lost'].contains(i.state) &&
          !onLine.contains(i.id) &&
          !inJob.contains(i.id) &&
          !inWish.contains(i.id))
        i,
  ];
}
