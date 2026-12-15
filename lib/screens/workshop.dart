// The Garage tab: the workshop itself, not the cars. Its shelf (tools,
// cleaners, paints…), spare parts not on a car, and what the place costs.
import 'package:garage_money/garage_money.dart';
import 'package:material_ui/material_ui.dart';

import '../edit.dart';
import '../inventory.dart' show shelfKindOf, sparesNotCopied, itemGroupKey;
import 'inventory.dart';
import '../format.dart';
import '../models.dart';
import '../allocation.dart' show fits;
import '../plan.dart';
import '../shelf.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

class WorkshopPage extends StatefulWidget {
  final int initialTab; // 0 shelf, 1 spare parts, 2 running costs
  const WorkshopPage({super.key, this.initialTab = 0});
  @override
  State<WorkshopPage> createState() => _WorkshopPageState();
}

class _WorkshopPageState extends State<WorkshopPage>
    with SingleTickerProviderStateMixin {
  late final tabs = TabController(
    length: 3,
    vsync: this,
    initialIndex: widget.initialTab,
  )..addListener(() => setState(() {}));

  @override
  void dispose() {
    tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('GARAGE', style: PL.display(26)),
        bottom: TabBar(
          controller: tabs,
          tabs: [
            Tab(text: 'Shelf (${st.shelf.length})'),
            Tab(
              text:
                  'Parts (${st.items.length + sparesNotCopied(st.parts, st.items).length})',
            ),
            const Tab(text: 'Running costs'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: Text(switch (tabs.index) {
          0 => 'Add to shelf',
          1 => 'Add part',
          _ => 'Add cost',
        }),
        onPressed: () => openPage(context, switch (tabs.index) {
          0 => const ShelfEditor(),
          1 => const ItemPage(),
          _ => const GarageCostEditor(),
        }),
      ),
      body: TabBarView(
        controller: tabs,
        children: const [ShelfTab(), InventoryTab(), _CostsTab()],
      ),
    );
  }
}

// ---------------- shelf ----------------

IconData shelfIcon(String kind) => switch (kind) {
  'Tool' => Icons.build_outlined,
  'Cleaner' => Icons.cleaning_services_outlined,
  'Paint' || 'Primer' => Icons.format_paint_outlined,
  'Adhesive' => Icons.join_full_outlined,
  'Fluid' => Icons.water_drop_outlined,
  _ => Icons.inventory_2_outlined,
};

/// The garage shelf: tools, cleaners, paints and fluids. Also shown in a
/// car's Parts & spares in simple mode (owner 2026-12-08).
class ShelfTab extends StatefulWidget {
  const ShelfTab({super.key});
  @override
  State<ShelfTab> createState() => _ShelfTabState();
}

class _ShelfTabState extends State<ShelfTab> {
  bool showUsedUp = false;

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final kinds = {for (final x in st.shelf) x.kind}.toList()..sort();
    return Searchable(
      hint: 'Search tools and supplies',
      chips: kinds.length > 1 ? kinds : const [],
      builder: (q, kind) {
        final usedUp = st.shelf.where((x) => x.isUsedUp).length;
        final list = [
          for (final x in st.shelf)
            if ((showUsedUp || !x.isUsedUp) &&
                (kind.isEmpty || x.kind == kind) &&
                matchesQuery(q, [
                  x.name,
                  x.brand,
                  x.kind,
                  x.place,
                  x.usedOn,
                  x.note,
                ]))
              x,
        ];
        return ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            for (final x in list)
              ListTile(
                leading: Icon(shelfIcon(x.kind)),
                title: Text(
                  [x.brand, x.name].where((s) => s.isNotEmpty).join(' '),
                ),
                subtitle: Text(
                  [
                    x.kind,
                    if (x.qty.isNotEmpty) x.qty,
                    if (x.place.isNotEmpty) x.place,
                    if (x.usedOn.isNotEmpty) 'used on ${x.usedOn}',
                    if (x.uses.isNotEmpty)
                      'last used ${fmtD(x.uses.last.tarih)} on '
                          '${st.car(x.uses.last.car)?.title ?? 'a car'}',
                    if (x.isUsedUp) 'used up ${fmtD(x.usedUp)}',
                  ].join(' · '),
                ),
                onTap: () => openPage(context, ShelfEditor(item: x)),
              ),
            if (usedUp > 0)
              TextButton(
                onPressed: () => setState(() => showUsedUp = !showUsedUp),
                child: Text(
                  showUsedUp ? 'Hide used up' : 'Show used up ($usedUp)',
                ),
              ),
            if (st.shelf.isEmpty)
              const Empty(
                'Tools, cleaners, paints, primers, adhesives and fluids: things '
                'that belong to the garage, not to one car.',
              )
            else if (list.isEmpty)
              const Empty('Nothing matches.'),
          ],
        );
      },
    );
  }
}

class ShelfEditor extends StatefulWidget {
  final ShelfItem? item;

  /// A new shelf item made from a purchase: its fields, including the
  /// purchase link (costCar, cost). Saving marks the purchase 'shelf'.
  final Map<String, dynamic>? preset;
  const ShelfEditor({super.key, this.item, this.preset});
  @override
  State<ShelfEditor> createState() => _ShelfEditorState();
}

class _ShelfEditorState extends State<ShelfEditor> {
  late final x =
      widget.item ??
      (widget.preset == null ? null : ShelfItem('', widget.preset!));
  late final isNew = widget.item == null;
  late final name = TextEditingController(text: x?.name);
  late final brand = TextEditingController(text: x?.brand);
  late final qty = TextEditingController(text: x?.qty);
  late final place = TextEditingController(text: x?.place);
  late final usedOn = TextEditingController(text: x?.usedOn);
  late final note = TextEditingController(text: x?.note);
  late String kind = x?.kind ?? 'Tool';

  /// The purchase: a car's ledger cost, or a garage cost ([garageLedger]).
  late String costCar = x?.costCar ?? '';
  late String cost = x?.cost ?? '';

  @override
  void dispose() {
    name.dispose();
    brand.dispose();
    qty.dispose();
    place.dispose();
    usedOn.dispose();
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(isNew ? 'Add to shelf' : 'Shelf item'),
        actions: [
          if (!isNew)
            IconButton(
              tooltip: 'Move to parts',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () async {
                final live = _live(st);
                if (live == null) return;
                final why = st.whyNotToParts(live);
                if (why.isNotEmpty) {
                  return snack(context, 'Cannot move to parts: $why.');
                }
                if (!await confirm(
                  context,
                  'Move to parts?',
                  '${live.name} becomes a part in stock in the workshop, with '
                      'the same purchase.',
                )) {
                  return;
                }
                final no = await st.moveShelfToParts(live);
                if (!context.mounted) return;
                if (no.isNotEmpty) return snack(context, 'Not moved: $no.');
                Navigator.pop(context);
              },
            ),
          if (!isNew)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirm(
                  context,
                  'Delete from the shelf?',
                  x!.name,
                )) {
                  return;
                }
                if (!context.mounted) return;
                st.deleteDoc(st.shelfRef, x!.id);
                Navigator.pop(context);
              },
            ),
          TextButton(
            onPressed: () async {
              if (name.text.trim().isEmpty) return snack(context, 'Name it.');
              final r = await st.saveShelfChecked({
                // As stored now: keeps uses and used up recorded meanwhile.
                ...?(_live(st)?.data ?? x?.data),
                'name': name.text,
                'brand': brand.text,
                'kind': kind,
                'qty': qty.text,
                'place': place.text,
                'usedOn': usedOn.text,
                'note': note.text,
                'costCar': cost.isEmpty ? '' : costCar,
                'cost': cost,
              }, id: isNew ? null : x?.id);
              if (!context.mounted || !linkSaved(context, r)) return;
              final p = widget.preset;
              if (isNew &&
                  p != null &&
                  '${p['cost'] ?? ''}'.isNotEmpty &&
                  p['costCar'] != garageLedger) {
                st.setCostInv('${p['costCar']}', '${p['cost']}', 'shelf');
              }
              Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ChoiceRow(shelfKinds, kind, (v) => setState(() => kind = v)),
          tf(name, 'Name', autofocus: isNew, help: 'e.g. Leather Dye Black'),
          tf(brand, 'Brand', help: 'e.g. Colourlock'),
          tf(qty, 'How much is left', help: 'e.g. 1 can, 0,5 L, half'),
          tf(place, 'Where it is kept'),
          if (usedOn.text.isNotEmpty) tf(usedOn, 'Used on (earlier notes)'),
          tf(note, 'Note', lines: 4),
          const SectionTitle('Used on cars'),
          ..._inUse(context, st),
          const SectionTitle('Purchase'),
          ..._purchase(context, st),
        ],
      ),
    );
  }

  /// The item as it is now (uses change while this page is open).
  ShelfItem? _live(Store st) =>
      isNew ? null : st.shelf.where((s) => s.id == x?.id).firstOrNull;

  List<Widget> _inUse(BuildContext context, Store st) {
    final live = _live(st);
    if (live == null) {
      return const [
        Text(
          'Save the item first; then you can record when it is used.',
          style: TextStyle(color: PL.muted, fontSize: 12),
        ),
      ];
    }
    final g = live.garageBought
        ? st.gcosts.where((c) => c.id == live.cost).firstOrNull
        : null;
    return [
      for (final u in live.uses.reversed)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.history),
          title: Text(
            '${fmtD(u.tarih)} · ${st.car(u.car)?.title ?? '(car removed)'}',
          ),
          subtitle: Text(
            [
              if (u.job.isNotEmpty)
                st
                        .jobsOf(u.car)
                        .where((j) => j.id == u.job)
                        .firstOrNull
                        ?.title ??
                    '(Work done removed)',
              if (u.note.isNotEmpty) u.note,
              if ((u.charge ?? 0) > 0 && g != null)
                'charged ${amt(u.charge, g.pb)} to the car',
            ].join(' · '),
          ),
          onTap: () => openPage(context, ShelfUseEditor(item: live, use: u)),
        ),
      Wrap(
        spacing: 8,
        children: [
          OutlinedButton.icon(
            icon: const Icon(Icons.directions_car_outlined),
            label: const Text('Used on a car…'),
            onPressed: st.cars.isEmpty
                ? null
                : () => openPage(context, ShelfUseEditor(item: live)),
          ),
          OutlinedButton.icon(
            icon: Icon(live.isUsedUp ? Icons.undo : Icons.block),
            label: Text(
              live.isUsedUp
                  ? 'Back on the shelf (used up ${fmtD(live.usedUp)})'
                  : 'Used up…',
            ),
            onPressed: () async {
              if (live.isUsedUp) {
                st.setShelfUsedUp(live.id, '');
                return;
              }
              final d = await pickDate(context, todayStr());
              if (d != null) st.setShelfUsedUp(live.id, d);
            },
          ),
        ],
      ),
    ];
  }

  List<Widget> _purchase(BuildContext context, Store st) {
    if (cost.isNotEmpty) {
      final garage = costCar == garageLedger;
      final g = garage
          ? st.gcosts.where((c) => c.id == cost).firstOrNull
          : null;
      final c = garage
          ? null
          : st.costsOf(costCar).where((c) => c.id == cost).firstOrNull;
      final title = g != null
          ? (g.item.isEmpty ? g.kind : g.item)
          : c?.item ?? '(purchase not found)';
      final sub = [
        garage ? 'Garage costs' : st.car(costCar)?.title ?? '',
        if (g != null) ...[amt(g.tutar, g.pb), fmtD(g.tarih)],
        if (c != null) ...[amt(c.tutar, c.pb), fmtD(c.tarih)],
      ].where((t) => t.isNotEmpty).join(' · ');
      return [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.receipt_long),
          title: Text(title),
          subtitle: Text(sub),
          onTap: g == null
              ? null
              : () => openPage(context, GarageCostEditor(cost: g)),
          trailing: IconButton(
            tooltip: 'Unlink the purchase',
            icon: const Icon(Icons.link_off),
            onPressed: (_live(st)?.charged ?? 0) > 0
                ? () => snack(
                    context,
                    'Uses charge part of this purchase to cars. Remove those '
                    'charges first.',
                  )
                : () => setState(() {
                    cost = '';
                    costCar = '';
                  }),
          ),
        ),
      ];
    }
    return [
      const Text(
        'Counted once: in the garage costs, or in a car\'s ledger when '
        'bought for that car.',
        style: TextStyle(color: PL.muted, fontSize: 12),
      ),
      Wrap(
        spacing: 8,
        children: [
          OutlinedButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Record the purchase'),
            onPressed: () async {
              final id = await openPage<String>(
                context,
                GarageCostEditor(
                  forShelf: name.text.trim().isEmpty ? 'shelf' : name.text,
                ),
              );
              if (id != null && mounted) {
                setState(() {
                  costCar = garageLedger;
                  cost = id;
                });
              }
            },
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.link),
            label: const Text('Link a garage cost'),
            onPressed: st.gcosts.isEmpty
                ? null
                : () async {
                    final id = await _pickGarageCost(context, st);
                    if (id != null && mounted) {
                      setState(() {
                        costCar = garageLedger;
                        cost = id;
                      });
                    }
                  },
          ),
        ],
      ),
    ];
  }

  Future<String?> _pickGarageCost(BuildContext context, Store st) {
    final list = [
      for (final c in st.gcosts)
        if (!c.monthly) c,
    ]..sort((a, b) => b.tarih.compareTo(a.tarih));
    return showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (s) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final c in list)
              ListTile(
                title: Text(c.item.isEmpty ? c.kind : c.item),
                subtitle: Text(
                  [
                    c.kind,
                    fmtD(c.tarih),
                    amt(c.tutar, c.pb),
                    for (final o in st.shelf)
                      if (o.garageBought && o.cost == c.id && o.id != x?.id)
                        'on the shelf as ${o.name}',
                  ].join(' · '),
                ),
                onTap: () => Navigator.pop(s, c.id),
              ),
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('No one-off garage costs yet.'),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------- spare parts ----------------

class PartEditor extends StatefulWidget {
  final SparePart? part;
  final String carId;
  const PartEditor({super.key, this.part, this.carId = ''});
  @override
  State<PartEditor> createState() => _PartEditorState();
}

class _PartEditorState extends State<PartEditor> {
  late final x = widget.part;
  late final name = TextEditingController(text: x?.name);
  late final partNo = TextEditingController(text: x?.partNo);
  late final place = TextEditingController(text: x?.place);
  late final note = TextEditingController(text: x?.note);
  late String status = x?.status ?? partStatuses.first;
  late String carId = x?.carId ?? widget.carId;

  @override
  void dispose() {
    name.dispose();
    partNo.dispose();
    place.dispose();
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(x == null ? 'Add spare part' : 'Spare part'),
        actions: [
          if (x != null)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirm(context, 'Delete this part?', x!.name)) {
                  return;
                }
                if (!context.mounted) return;
                st.deleteDoc(st.partsRef, x!.id);
                Navigator.pop(context);
              },
            ),
          TextButton(
            onPressed: () {
              if (name.text.trim().isEmpty) {
                return snack(context, 'Name the part.');
              }
              st.savePart({
                'name': name.text,
                'partNo': partNo.text,
                'carId': carId,
                'status': status,
                'place': place.text,
                'note': note.text,
              }, id: x?.id);
              Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          tf(name, 'Part', autofocus: x == null),
          tf(partNo, 'Part number'),
          ChoiceRow(partStatuses, status, (v) => setState(() => status = v)),
          DropdownButtonFormField<String>(
            initialValue: st.car(carId) == null ? '' : carId,
            decoration: const InputDecoration(labelText: 'For'),
            items: [
              const DropdownMenuItem(
                value: '',
                child: Text('The garage (no car)'),
              ),
              for (final c in st.cars)
                DropdownMenuItem(value: c.id, child: Text(c.title)),
            ],
            onChanged: (v) => setState(() => carId = v ?? ''),
          ),
          const SizedBox(height: 12),
          tf(place, 'Where it is kept'),
          tf(note, 'Note', lines: 4),
        ],
      ),
    );
  }
}

// ---------------- running costs ----------------

class _CostsTab extends StatelessWidget {
  const _CostsTab();
  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final m = st.money;
    final cur = st.garageCurrency;
    final t = garageTotals(
      st.gcosts,
      m,
      charged: garageUsedByCost(st.shelf, st.jobsByCar, st.gcosts),
    );
    double v(Sum s) => s.inCur(cur);
    return Searchable(
      hint: 'Search running costs',
      builder: (q, _) => ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Wrap(
              spacing: 26,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                Stat(cm(v(t.thisMonth), cur), 'This month'),
                Stat(cm(v(t.thisYear), cur), 'This year', size: 20),
                Stat(cm(v(t.all), cur), 'All time', size: 20),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'USD', label: Text('USD')),
                    ButtonSegment(value: 'EUR', label: Text('EUR')),
                    ButtonSegment(value: 'TL', label: Text('TL')),
                  ],
                  selected: {cur},
                  onSelectionChanged: (s) => st.saveGarageCurrency(s.first),
                ),
              ],
            ),
          ),
          if (t.badDates.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Text(
                [
                  for (final c in t.badDates.take(5))
                    'Fix the date of "${c.item}": '
                        '"${c.tarih}${c.until.isEmpty ? '' : ' → ${c.until}'}"'
                        ' is not a valid date.',
                  if (t.badDates.length > 5)
                    '…and ${t.badDates.length - 5} more.',
                ].join('\n'),
                style: const TextStyle(color: PL.red, fontSize: 12.5),
              ),
            ),
          if (t.byKind.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Text(
                [
                  for (final e in t.byKind.entries)
                    '${e.key} ${cm(v(e.value), cur)}',
                ].join(' · '),
                style: const TextStyle(color: PL.muted, fontSize: 12),
              ),
            ),
          const SectionTitle('Costs'),
          for (final c in st.gcosts)
            if (matchesQuery(q, [c.item, c.kind, c.tarih, '${c.tutar ?? ''}']))
              ListTile(
                title: Text(c.item.isEmpty ? c.kind : c.item),
                subtitle: Text(
                  [
                    c.kind,
                    c.monthly
                        ? 'monthly from ${fmtD(c.tarih)}${c.until.isEmpty ? '' : ' to ${fmtD(c.until)}'}'
                        : fmtD(c.tarih),
                    if (st.shelf.any((x) => x.garageBought && x.cost == c.id))
                      'on the shelf',
                  ].join(' · '),
                ),
                trailing: Text(
                  '${amt(c.tutar, c.pb)}${c.monthly ? '/mo' : ''}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                onTap: () => openPage(context, GarageCostEditor(cost: c)),
              ),
          if (st.gcosts.isEmpty)
            const Empty(
              'Rent, electricity, water, internet, insurance: what the garage '
              'itself costs. A monthly cost fills itself in every month. These '
              'stay off the cars\' totals.',
            ),
        ],
      ),
    );
  }
}

class GarageCostEditor extends StatefulWidget {
  final GarageCost? cost;

  /// Recording the purchase of a shelf item (its name): the page closes
  /// with the new cost's id, and the shelf item links to it.
  final String forShelf;
  const GarageCostEditor({super.key, this.cost, this.forShelf = ''});
  @override
  State<GarageCostEditor> createState() => _GarageCostEditorState();
}

class _GarageCostEditorState extends State<GarageCostEditor> {
  late final c = widget.cost;
  late final item = TextEditingController(
    text: c?.item ?? (widget.forShelf == 'shelf' ? '' : widget.forShelf),
  );
  late bool toShelf = false;
  // Stage 3 follow-up (V-29): a garage purchase of parts makes its parts
  // right after saving, without reopening it.
  late bool toParts = false;
  late final amount = TextEditingController(
    text: c == null ? '' : amountText(c!.tutar, c!.tutarF),
  );
  late final note = TextEditingController(text: c?.note);
  late String kind =
      c?.kind ?? (widget.forShelf.isEmpty ? 'Rent' : 'Consumables');
  late String pb = c?.pb ?? 'TL';
  late String date = c?.tarih ?? todayStr();
  late bool monthly = c?.monthly ?? false;
  late String until = c?.until ?? '';

  @override
  void dispose() {
    item.dispose();
    amount.dispose();
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(c == null ? 'Garage purchase or cost' : 'Garage cost'),
        actions: [
          if (c != null)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final on = st.shelf.where(
                  (x) => x.garageBought && x.cost == c!.id,
                );
                if (on.isNotEmpty) {
                  return snack(
                    context,
                    'This is the purchase of ${on.first.name} on the shelf. '
                    'Unlink it there first.',
                  );
                }
                // Stage 3: parts made from it, or Work done shares.
                final parts = st.items.where(
                  (i) => i.costCar == garageLedger && i.cost == c!.id,
                );
                final used =
                    jobSharesByGarageCost(st.jobsByCar, [c!])[c!.id] ?? 0;
                if (parts.isNotEmpty || used > 0) {
                  return snack(
                    context,
                    parts.isNotEmpty
                        ? 'Parts are made from this purchase '
                              '(${parts.first.name}). It stays.'
                        : 'Work done records carry part of this purchase. '
                              'It stays.',
                  );
                }
                if (!await confirm(context, 'Delete this cost?', c!.item)) {
                  return;
                }
                if (!context.mounted) return;
                st.deleteDoc(st.gcostsRef, c!.id);
                Navigator.pop(context);
              },
            ),
          TextButton(
            onPressed: () async {
              final a = parseAmt(amount.text);
              if (a.err || a.v == null) {
                return snack(context, 'Enter the amount.');
              }
              if (monthly &&
                  st.shelf.any((x) => x.garageBought && x.cost == c?.id)) {
                return snack(
                  context,
                  'A shelf item\'s purchase is a one-off cost, not monthly.',
                );
              }
              final charged = c == null
                  ? 0.0
                  : garageUsedByCost(
                          st.shelf,
                          st.jobsByCar,
                          st.gcosts,
                        )[c!.id] ??
                        0.0;
              if (!fits(a.v!, 0, charged)) {
                return snack(
                  context,
                  'Shelf uses and Work done records take ${amt(charged, pb)} '
                  'of this purchase. The amount cannot be lower.',
                );
              }
              final id = st.saveGarageCost({
                'item': item.text,
                'kind': kind,
                'tutar': a.v,
                'tutarF': a.f,
                'pb': pb,
                'tarih': date,
                'monthly': monthly,
                'until': monthly ? until : '',
                'note': note.text,
              }, id: c?.id);
              if (widget.forShelf.isNotEmpty) {
                return Navigator.pop(context, id);
              }
              if (c == null && toParts && !monthly) {
                await createPartsFromPurchase(
                  context,
                  garageLedger,
                  Cost(id, {
                    'item': item.text,
                    'tutar': a.v,
                    'pb': pb,
                    'tarih': date,
                  }),
                );
                if (context.mounted) Navigator.pop(context);
                return;
              }
              if (c == null && toShelf) {
                // The shelf item takes this page's place.
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(
                    builder: (_) => StoreScope(
                      store: st,
                      child: ShelfEditor(
                        preset: {
                          'name': item.text.trim(),
                          'kind': shelfKindOf(item.text),
                          'costCar': garageLedger,
                          'cost': id,
                        },
                      ),
                    ),
                  ),
                );
                return;
              }
              Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ChoiceRow(
            garageCostKinds,
            kind,
            (v) => setState(() {
              kind = v;
              if (c == null && widget.forShelf.isEmpty) {
                toParts = v == 'Parts';
                if (toParts) toShelf = false;
              }
            }),
          ),
          tf(item, 'Description (optional)'),
          Row(
            children: [
              Expanded(child: tf(amount, 'Amount', kb: decimalKb)),
              const SizedBox(width: 12),
              SegmentedButton<String>(
                segments: [
                  for (final p in currencies)
                    ButtonSegment(value: p, label: Text(p)),
                ],
                selected: {pb},
                onSelectionChanged: (x) => setState(() => pb = x.first),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.event),
              label: Text(
                '${monthly ? 'First paid' : 'Paid'} on ${fmtD(date)}',
              ),
              onPressed: () async {
                final p = await pickDate(context, date);
                if (p != null) setState(() => date = p);
              },
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Repeats every month'),
            subtitle: const Text(
              'Rent, utilities: counted each month until you stop it',
            ),
            value: monthly,
            onChanged: (v) => setState(() => monthly = v),
          ),
          if (monthly)
            Row(
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.event_busy),
                  label: Text(
                    until.isEmpty ? 'Still running' : 'Ends ${fmtD(until)}',
                  ),
                  onPressed: () async {
                    final p = await pickDate(
                      context,
                      until.isEmpty ? todayStr() : until,
                    );
                    if (p != null) setState(() => until = p);
                  },
                ),
                if (until.isNotEmpty)
                  TextButton(
                    onPressed: () => setState(() => until = ''),
                    child: const Text('Clear'),
                  ),
              ],
            ),
          const SizedBox(height: 12),
          tf(note, 'Note', lines: 4),
          if (c == null && widget.forShelf.isEmpty && !monthly)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Put it on the shelf'),
              subtitle: const Text(
                'A tool or consumable: add it to the shelf, linked to this '
                'cost',
              ),
              value: toShelf,
              onChanged: (v) => setState(() {
                toShelf = v;
                if (v) toParts = false;
              }),
            ),
          if (c == null && widget.forShelf.isEmpty && !monthly)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Make parts from it'),
              subtitle: const Text(
                'Parts for any car: they wait in Parts with their price; '
                'fitting one moves its share to that car',
              ),
              value: toParts,
              onChanged: (v) => setState(() {
                toParts = v;
                if (v) toShelf = false;
              }),
            ),
          // Stage 3: parts not bought for one car stay a garage cost; a
          // piece fitted in a Work done moves only its share to that car.
          if (c != null &&
              !c!.monthly &&
              !st.shelf.any((x) => x.garageBought && x.cost == c!.id))
            ..._garageParts(context, st, c!),
          for (final x in st.shelf)
            if (c != null && x.garageBought && x.cost == c!.id)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.inventory_2_outlined),
                title: Text('On the shelf: ${x.name}'),
                onTap: () => openPage(context, ShelfEditor(item: x)),
              ),
        ],
      ),
    );
  }
}

/// Parts made from garage cost [c], what Work done records took of it,
/// and the button to make parts (Stage 3).
List<Widget> _garageParts(BuildContext context, Store st, GarageCost c) {
  final parts = [
    for (final i in st.items)
      if (i.costCar == garageLedger && i.cost == c.id) i,
  ];
  final left = garageLeft(c, st.shelf, st.jobsByCar);
  return [
    const SizedBox(height: 8),
    if (parts.isEmpty)
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          icon: const Icon(Icons.add_box_outlined),
          label: const Text('Make parts from this purchase'),
          onPressed: () => createPartsFromPurchase(
            context,
            garageLedger,
            Cost(c.id, {
              'item': c.item,
              'tutar': c.tutar,
              'pb': c.pb,
              'tarih': c.tarih,
            }),
          ),
        ),
      )
    else ...[
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.category_outlined),
        title: Text('${parts.length} part(s) made from it'),
        subtitle: Text(
          '${parts.where((i) => i.inStock).length} in stock · '
          '${amt(left, c.pb)} still a garage cost',
        ),
        onTap: () =>
            openPage(context, ItemGroupPage(key0: itemGroupKey(parts.first))),
      ),
    ],
  ];
}

/// One use of shelf item [item] on a car (v0.24.4): car, day, optional
/// Work done and note, and, for a garage purchase, an optional charge of
/// part of it to that car.
class ShelfUseEditor extends StatefulWidget {
  final ShelfItem item;
  final ShelfUse? use;
  const ShelfUseEditor({super.key, required this.item, this.use});
  @override
  State<ShelfUseEditor> createState() => _ShelfUseEditorState();
}

class _ShelfUseEditorState extends State<ShelfUseEditor> {
  late final u = widget.use;
  late String car = u?.car ?? '';
  late String date = u?.tarih ?? todayStr();
  late String job = u?.job ?? '';
  late CostType type = u?.type ?? CostType.maintenance;
  late final note = TextEditingController(text: u?.note);
  late final charge = TextEditingController(
    text: (u?.charge ?? 0) > 0 ? amountText(u!.charge, '') : '',
  );

  @override
  void dispose() {
    note.dispose();
    charge.dispose();
    super.dispose();
  }

  Future<void> _save(Store st, {bool remove = false}) async {
    if (car.isEmpty) return snack(context, 'Pick the car.');
    final a = parseAmt(charge.text);
    if (a.err) return snack(context, 'Check the amount.');
    final r = await st.saveShelfUse(widget.item.id, {
      'id': u?.id ?? '',
      'tarih': date,
      'car': car,
      'job': job,
      'note': note.text.trim(),
      if ((a.v ?? 0) > 0) ...{'charge': a.v, 'type': type.key},
    }, remove: remove);
    if (!mounted || !linkSaved(context, r)) return;
    // Logged without amounts.
    st.logChange(
      car,
      remove
          ? 'Shelf: use of ${widget.item.name} removed'
          : 'Shelf: ${widget.item.name} used'
                '${note.text.trim().isEmpty ? '' : ' (${note.text.trim()})'}',
      group: 'Shelf',
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final g = widget.item.garageBought
        ? st.gcosts.where((c) => c.id == widget.item.cost).firstOrNull
        : null;
    final left = g == null || g.monthly
        ? null
        : garageLeft(
            g,
            st.shelf,
            st.jobsByCar,
            item: widget.item.id,
            exceptUse: u?.id ?? '',
          );
    final jobs = car.isEmpty ? const <Job>[] : st.jobsOf(car);
    return Scaffold(
      appBar: AppBar(
        title: Text('Use of ${widget.item.name}'),
        actions: [
          if (u != null)
            IconButton(
              tooltip: 'Remove this use',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (await confirm(context, 'Remove this use?', fmtD(date)) &&
                    context.mounted) {
                  await _save(st, remove: true);
                }
              },
            ),
          TextButton(onPressed: () => _save(st), child: const Text('Save')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<String>(
            initialValue: st.car(car) == null ? null : car,
            decoration: const InputDecoration(labelText: 'Car'),
            items: [
              for (final c in st.cars)
                DropdownMenuItem(value: c.id, child: Text(c.title)),
            ],
            onChanged: (v) => setState(() {
              car = v ?? '';
              job = '';
            }),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.event),
              label: Text('Used on ${fmtD(date)}'),
              onPressed: () async {
                final p = await pickDate(context, date);
                if (p != null) setState(() => date = p);
              },
            ),
          ),
          if (jobs.isNotEmpty)
            DropdownButtonFormField<String>(
              initialValue: jobs.any((j) => j.id == job) ? job : '',
              decoration: const InputDecoration(
                labelText: 'Work done (optional)',
              ),
              items: [
                const DropdownMenuItem(value: '', child: Text('None')),
                for (final j in [
                  ...jobs,
                ]..sort((a, b) => b.tarih.compareTo(a.tarih)))
                  DropdownMenuItem(
                    value: j.id,
                    child: Text(
                      '${fmtD(j.tarih)} · ${j.title}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => job = v ?? ''),
            ),
          tf(note, 'Note', help: 'e.g. half a bottle, top-up 0,5 L'),
          if (left != null) ...[
            const SectionTitle('Charge to this car (optional)'),
            tf(
              charge,
              'Amount (${g!.pb})',
              kb: decimalKb,
              help:
                  'Blank: stays a garage cost. Up to ${amt(left, g.pb)} of '
                  '${amt(g.tutar, g.pb)} is left to charge.',
            ),
            SegmentedButton<CostType>(
              segments: [
                for (final t in [CostType.maintenance, CostType.restoration])
                  ButtonSegment(value: t, label: Text(t.label)),
              ],
              selected: {type},
              onSelectionChanged: (v) => setState(() => type = v.first),
            ),
          ] else
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'The money stays where the purchase is: no charge per use.',
                style: TextStyle(color: PL.muted, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}
