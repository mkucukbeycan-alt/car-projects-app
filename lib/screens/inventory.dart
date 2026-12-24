// Physical inventory (ADR-1, Phase 3): one record per physical part, in
// the workshop or on a car, linked to the purchase it came from. Moving,
// fitting and selling change the record's fields, never its id.
import 'package:garage_money/garage_money.dart' show todayStr;
import 'package:material_ui/material_ui.dart';

import '../tidy_parts.dart';
import 'parts_map.dart';
import '../format.dart';
import '../assembly.dart';
import '../inventory.dart';
import '../job_parts.dart' show handPiecesOfPurchase, jobsPayingFor, pieceShare;
import '../models.dart';
import '../part_history.dart';
import '../location.dart';
import 'location_picker.dart';
import '../readiness.dart' show inHandStates;
import '../shelf.dart';
import '../store.dart';
import '../sync.dart';
import '../theme.dart';
import '../widgets.dart';
import 'build_sheet.dart' show PhotoPage, PhotoTile, PhotoInbox, addPhoto;
import 'jobs.dart' show JobEditor;
import 'notebook.dart' show WishEditor;
import 'part_record.dart' show PartRecordPage;
import 'workshop.dart' show ShelfEditor, ShelfTab;

String _where(Store st, Item i) {
  final car = st.car(i.carId)?.title ?? 'Workshop';
  // Parts first: the location from the fixed list, else the old position.
  final l = locText(i.loc);
  // On an engine or gearbox (lib/assembly.dart): that first.
  if (i.fitted && i.on.isNotEmpty) {
    final a = st.item(i.on);
    return [
      'On ${a?.name ?? 'a part no longer recorded'}',
      if (a != null && !a.fitted) '${a.state.toLowerCase()} · $car' else car,
    ].join(' · ');
  }
  if (i.fitted) {
    final slot = i.slot.isEmpty
        ? null
        : st.buildOf(i.carId).where((b) => b.id == i.slot).firstOrNull;
    return [car, if (l.isNotEmpty) l else ?slot?.name].join(' · ');
  }
  return [
    car,
    if (l.isNotEmpty) l,
    if (i.location.isNotEmpty) i.location,
  ].join(' · ');
}

/// The purchase an item came from, if it still exists.
/// A garage-cost purchase (Stage 3) comes as a cost-like record under its
/// '@garage:' id.
Cost? purchaseOf(Store st, Item i) => i.cost.isEmpty
    ? null
    : i.costCar == garageLedger
    ? garageCostsAsCosts(st.gcosts.where((g) => g.id == i.cost)).firstOrNull
    : st.costsOf(i.costCar).where((c) => c.id == i.cost).firstOrNull;

/// The Parts tab of the workshop: every physical item, by state.
class InventoryTab extends StatelessWidget {
  const InventoryTab({super.key});
  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final old = sparesNotCopied(st.parts, st.items);
    final unlinked = unlinkedPurchases(
      st.costs,
      st.items,
      jobsByCar: st.jobs,
    ).length;
    final twins = partShelfTwins(st.items, st.shelf);
    // Linked nowhere (owner 2026-12-20: "hard to find blank parts").
    final free = {
      for (final i in unlinkedItems(
        st.items,
        build: st.build,
        jobs: st.jobs,
        wish: st.wish,
      ))
        i.id,
    };
    return Searchable(
      hint: 'Search parts: name, part number, place, car',
      chips: [
        notLinkedChip,
        ...itemStates,
        'Workshop',
        for (final c in st.cars) c.title,
      ],
      chipLabel: (c) => c == notLinkedChip ? '$c (${free.length})' : c,
      builder: (q, chip) {
        final byState = <String, List<Item>>{};
        for (final i in st.items) {
          final carName = st.car(i.carId)?.title ?? 'Workshop';
          if (chip == notLinkedChip) {
            if (!free.contains(i.id)) continue;
          } else if (chip.isNotEmpty && chip != i.state && chip != carName) {
            continue;
          }
          if (!matchesQuery(q, [
            i.name,
            i.partNo,
            i.brand,
            i.location,
            i.note,
            carName,
            // "under the hood": search by location words too.
            locText(st.locOfItem(i)),
          ])) {
            continue;
          }
          byState.putIfAbsent(i.state, () => []).add(i);
        }
        return ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            if (old.isNotEmpty)
              Card(
                margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                child: ListTile(
                  leading: const Icon(Icons.move_down, color: PL.yellow),
                  title: Text(
                    '${old.length} spare part(s) from the old list are not '
                    'in the inventory yet',
                  ),
                  subtitle: const Text(
                    'Review and copy them, keeping their ids',
                  ),
                  onTap: () => openPage(context, const SpareCopyPage()),
                ),
              ),
            if (twins.isNotEmpty)
              Card(
                margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                child: ListTile(
                  leading: const Icon(Icons.copy_all, color: PL.orange),
                  title: Text(
                    'Recorded twice: as a part and on the shelf '
                    '(${twins.length})',
                  ),
                  subtitle: const Text('Keep one of each pair'),
                  onTap: () => openPage(context, const PartShelfTwinsPage()),
                ),
              ),
            Card(
              margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: ListTile(
                leading: const Icon(Icons.receipt_long_outlined),
                title: Text('Purchases not linked to a part ($unlinked)'),
                subtitle: const Text(
                  'Make parts from a purchase, link it, or mark it as not a '
                  'part (labour, shipping)',
                ),
                onTap: () => openPage(context, const UnlinkedPurchasesPage()),
              ),
            ),
            for (final s in itemStates)
              if (byState[s] != null) ...[
                SectionTitle('$s (${byState[s]!.length})'),
                for (final g in groupItems(byState[s]!))
                  if (g.length == 1) ItemTile(g.single) else ItemGroupTile(g),
              ],
            if (st.items.isEmpty)
              const Empty(
                'Each physical part you own, once: in the workshop or on a '
                'car, with the purchase it came from.',
              )
            else if (byState.isEmpty)
              const Empty('Nothing matches.'),
            if (old.isNotEmpty && chip != notLinkedChip) ...[
              SectionTitle('Old spare parts list (${old.length})'),
              for (final p in old)
                if (chip.isEmpty &&
                    matchesQuery(q, [
                      p.name,
                      p.partNo,
                      p.place,
                      p.note,
                      st.car(p.carId)?.title ?? '',
                    ]))
                  ListTile(
                    onTap: () => openPage(context, const SpareCopyPage()),
                    dense: true,
                    title: Text(p.name),
                    subtitle: Text(
                      [
                        p.status,
                        st.car(p.carId)?.title ?? 'Garage',
                        if (p.place.isNotEmpty) p.place,
                      ].join(' · '),
                    ),
                  ),
            ],
          ],
        );
      },
    );
  }
}

/// A car's parts and spares in simple mode (owner 2026-12-08): what is on
/// the car, the spares (this car's and the workshop's), and the garage
/// shelf (waxes, paints, fluids, tools).
class CarPartsView extends StatefulWidget {
  final Car car;
  const CarPartsView({super.key, required this.car});
  @override
  State<CarPartsView> createState() => _CarPartsViewState();
}

class _CarPartsViewState extends State<CarPartsView> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = widget.car;
    final byId = {for (final i in st.items) i.id: i};
    // On the car: an alternator on an engine still in stock is not.
    final on = [
      for (final i in st.items)
        if (i.carId == car.id && onCarNow(i, byId)) i,
    ];
    final spare = [
      for (final i in st.items)
        if ((i.carId == car.id || i.carId.isEmpty) &&
            (i.inStock || i.state == 'Ordered'))
          i,
    ];
    // Parts fitted on an engine or gearbox that is not on the car (owner
    // 2026-12-24: the Westar mounts on the spare SBF 302 were on no list).
    // Shown under Spares with the unit they are on, never counted as
    // loose spares.
    final onSpareUnit = [
      for (final i in st.items)
        if ((i.carId == car.id || i.carId.isEmpty) &&
            i.fitted &&
            i.on.isNotEmpty &&
            !onCarNow(i, byId))
          i,
    ];
    final free = {
      for (final i in unlinkedItems(
        spare,
        build: st.build,
        jobs: st.jobs,
        wish: st.wish,
      ))
        i.id,
    };
    final shelf = st.shelf.where((x) => !x.isUsedUp).length;
    final labels = [
      'On the car (${on.length})',
      'Spares (${spare.length})',
      'Shelf ($shelf)',
    ];
    // Recorded both as a part and on the shelf, for this car: shown on
    // every tab (owner 2026-12-15 could not find it in Garage › Parts).
    final twins = [
      for (final (i, x) in partShelfTwins(st.items, st.shelf))
        if (i.carId == car.id || i.costCar == car.id || x.costCar == car.id)
          (i, x),
    ];
    final checks =
        tidyProposals(st.buildOf(car.id)).length +
        doubleCounts(st.buildOf(car.id)).length;
    return Column(
      children: [
        Card(
          margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: ListTile(
            dense: true,
            leading: const Icon(Icons.account_tree_outlined),
            title: const Text('Parts map'),
            subtitle: Text(
              checks == 0
                  ? 'What is filed under each group of the car'
                  : 'What is filed where · $checks line'
                        '${checks == 1 ? '' : 's'} to check',
              style: TextStyle(color: checks == 0 ? PL.muted : PL.orange),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => openPage(context, PartsMapPage(car: car)),
          ),
        ),
        if (twins.isNotEmpty)
          Card(
            margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: ListTile(
              leading: const Icon(Icons.copy_all, color: PL.orange),
              title: Text(
                'Recorded twice: as a part and on the shelf '
                '(${twins.length})',
              ),
              subtitle: const Text('Tap to keep one of each pair'),
              onTap: () => openPage(context, const PartShelfTwinsPage()),
            ),
          ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
          child: Row(
            children: [
              for (var k = 0; k < labels.length; k++)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(labels[k]),
                    selected: tab == k,
                    onSelected: (_) => setState(() => tab = k),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: tab == 2
              ? const ShelfTab()
              : Searchable(
                  key: ValueKey('car-parts-$tab'),
                  hint: 'Search: name, part number, location',
                  chips: tab == 1 ? const [notLinkedChip] : const [],
                  chipLabel: (c) => '$c (${free.length})',
                  builder: (q, chip) {
                    bool hit(Item i) => matchesQuery(q, [
                      i.name,
                      i.partNo,
                      i.brand,
                      i.location,
                      i.note,
                      locText(st.locOfItem(i)),
                      st.item(i.on)?.name ?? '',
                    ]);
                    final list = [
                      for (final i in tab == 0 ? on : spare)
                        if ((chip != notLinkedChip || free.contains(i.id)) &&
                            hit(i))
                          i,
                    ];
                    final onUnits = tab == 1 && chip != notLinkedChip
                        ? [
                            for (final i in onSpareUnit)
                              if (hit(i)) i,
                          ]
                        : const <Item>[];
                    return ListView(
                      padding: const EdgeInsets.only(bottom: 96),
                      children: [
                        for (final g in groupItems(list))
                          if (g.length == 1)
                            ItemTile(g.single)
                          else
                            ItemGroupTile(g),
                        if (onUnits.isNotEmpty) ...[
                          SectionTitle(
                            'On a spare engine or gearbox (${onUnits.length})',
                          ),
                          for (final g in groupItems(onUnits))
                            if (g.length == 1)
                              ItemTile(g.single)
                            else
                              ItemGroupTile(g),
                        ],
                        if (list.isEmpty && onUnits.isEmpty)
                          Empty(
                            chip == notLinkedChip && q.isEmpty
                                ? 'Every spare is linked to a part line, a '
                                      'Work done or a wishlist item.'
                                : q.isNotEmpty || chip.isNotEmpty
                                ? 'Nothing matches.'
                                : tab == 0
                                ? 'No parts recorded on ${car.title} yet.'
                                : 'No spares recorded yet. Parts taken off '
                                      'and kept, or bought ahead, go here.',
                          ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }
}

/// The spares-list filter for parts linked nowhere (owner 2026-12-20).
const notLinkedChip = 'Not linked anywhere';

class ItemTile extends StatelessWidget {
  final Item item;
  const ItemTile(this.item, {super.key});
  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final i = item;
    return ListTile(
      title: Text(i.name),
      subtitle: Text(
        [
          if (i.unsure) 'not sure, check',
          if (i.partNo.isNotEmpty) i.partNo,
          _where(st, i),
          if (i.cost.isNotEmpty) 'from a purchase',
        ].join(' · '),
      ),
      onTap: () => openPage(context, ItemPage(item: i)),
    );
  }
}

/// Identical pieces in one state shown as one line (v0.24.5).
class ItemGroupTile extends StatelessWidget {
  final List<Item> pieces;
  const ItemGroupTile(this.pieces, {super.key});
  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final i = pieces.first;
    final places = {for (final p in pieces) _where(st, p)};
    final buys = {
      for (final p in pieces)
        if (p.cost.isNotEmpty) '${p.costCar}/${p.cost}',
    };
    return ListTile(
      title: Text('${groupName(pieces)} × ${pieces.length}'),
      subtitle: Text(
        [
          if (i.partNo.isNotEmpty) i.partNo,
          places.length == 1 ? places.single : '${places.length} places',
          if (buys.length == 1) 'from a purchase',
          if (buys.length > 1) 'from ${buys.length} purchases',
        ].join(' · '),
      ),
      onTap: () => openPage(context, ItemGroupPage(key0: itemGroupKey(i))),
    );
  }
}

/// All pieces of one group, every state: counts, take one, or open one.
class ItemGroupPage extends StatelessWidget {
  final String key0;
  const ItemGroupPage({super.key, required this.key0});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final pieces = [
      for (final i in st.items)
        if (itemGroupKey(i) == key0) i,
    ];
    if (pieces.isEmpty) {
      return Scaffold(
        appBar: AppBar(),
        body: const Empty('These parts are no longer in the inventory.'),
      );
    }
    final first = pieces.first;
    final stock = [
      for (final i in pieces)
        if (i.inStock) i,
    ];
    final spares = [
      for (final i in pieces)
        if (i.inStock || i.state == 'Ordered') i,
    ];
    return Scaffold(
      appBar: AppBar(title: Text('${groupName(pieces)} × ${pieces.length}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(groupCounts(pieces), style: PL.heading(16)),
          if (first.partNo.isNotEmpty)
            Text(first.partNo, style: const TextStyle(color: PL.muted)),
          const SizedBox(height: 8),
          const Text(
            'Each piece keeps its own record and history; you only pick how '
            'many, not which one.',
            style: TextStyle(color: PL.muted, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.build_circle_outlined),
                label: const Text('Fit 1 to a car…'),
                onPressed: stock.isEmpty
                    ? null
                    : () async {
                        final car = await pickCar(context, st);
                        if (car == null || !context.mounted) return;
                        // Prefer a piece already meant for that car.
                        final i =
                            stock.where((p) => p.carId == car.id).firstOrNull ??
                            stock.first;
                        var loc = i.loc;
                        if (loc.isEmpty) {
                          final l = await pickLocation(context, name: i.name);
                          if (l == null || !context.mounted) return;
                          loc = l;
                        }
                        final w = await askWhen(
                          context,
                          st,
                          i,
                          'When was it fitted?',
                        );
                        if (w == null || !context.mounted) return;
                        await st.fitItem(i, car.id, null, loc: loc, date: w);
                      },
              ),
              OutlinedButton.icon(
                key: const ValueKey('group-link-line'),
                icon: const Icon(Icons.link),
                label: const Text('Link to a part line…'),
                onPressed: spares.isEmpty
                    ? null
                    : () => linkItemToLine(
                        context,
                        st,
                        spares.first,
                        pieces: spares,
                      ),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.swap_horiz),
                label: const Text('Change 1…'),
                onPressed: stock.isEmpty
                    ? null
                    : () async {
                        final to = await showDialog<String>(
                          context: context,
                          builder: (d) => SimpleDialog(
                            title: const Text('One piece becomes'),
                            children: [
                              for (final s in const [
                                'Scrapped',
                                'For sale',
                                'Sold',
                                'Lost',
                              ])
                                SimpleDialogOption(
                                  onPressed: () => Navigator.pop(d, s),
                                  child: Text(s),
                                ),
                            ],
                          ),
                        );
                        if (to == null || !context.mounted) return;
                        // A piece not already in that state.
                        final i = stock.where((p) => p.state != to).firstOrNull;
                        if (i == null) return;
                        final r = await st.saveItemChecked({
                          ...i.toMap(),
                          'state': to,
                        }, id: i.id);
                        if (context.mounted) linkSaved(context, r);
                      },
              ),
            ],
          ),
          for (final s in itemStates)
            if (pieces.any((p) => p.state == s)) ...[
              SectionTitle('$s (${pieces.where((p) => p.state == s).length})'),
              for (final i in pieces)
                if (i.state == s) ItemTile(i),
            ],
        ],
      ),
    );
  }
}

/// One physical part: what it is, where it is, where it came from.
class ItemPage extends StatefulWidget {
  final Item? item;
  final String carId;
  const ItemPage({super.key, this.item, this.carId = ''});
  @override
  State<ItemPage> createState() => _ItemPageState();
}

class _ItemPageState extends State<ItemPage> {
  late final x = widget.item;
  late final name = TextEditingController(text: x?.name);
  late final partNo = TextEditingController(text: x?.partNo);
  late final brand = TextEditingController(text: x?.brand);
  late final location = TextEditingController(text: x?.location);
  late final note = TextEditingController(text: x?.note);
  late String state = x?.state ?? 'In stock';
  late String carId = x?.carId ?? widget.carId;
  // Lazy: first read in build. A fitted part with no location of its own
  // starts from its build sheet position's (owner 2026-12-15).
  late Map<String, String> loc = x == null
      ? const {}
      : StoreScope.of(context).locOfItem(x!);
  late bool unsure = x?.unsure ?? false;

  @override
  void dispose() {
    name.dispose();
    partNo.dispose();
    brand.dispose();
    location.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> _save(Store st) async {
    if (name.text.trim().isEmpty) return snack(context, 'Name the part.');
    final i = x == null ? null : st.item(x!.id) ?? x;
    // Fitted or taken off by the state chips: when? (owner 2026-12-15:
    // "today" was wrong for parts fitted long ago.)
    var when = todayStr();
    if (i != null && (state == 'Fitted') != i.fitted) {
      final w = await askWhen(
        context,
        st,
        i,
        state == 'Fitted' ? 'When was it fitted?' : 'When was it taken off?',
      );
      if (w == null || !mounted) return;
      when = w;
    }
    final r = await st.saveItemChecked({
      ...?i?.toMap(),
      'name': name.text.trim(),
      'partNo': partNo.text.trim(),
      'brand': brand.text.trim(),
      'location': location.text.trim(),
      'note': note.text.trim(),
      'state': state,
      'carId': carId,
      'loc': loc.isEmpty ? null : loc,
      'unsure': unsure ? true : null,
      // Leaving "Fitted" or changing car frees its position, and takes it
      // off the engine or gearbox it was on.
      if (i != null && (state != 'Fitted' || carId != i.carId)) 'slot': '',
      if (i != null &&
          i.on.isNotEmpty &&
          (state != 'Fitted' || carId != i.carId))
        'on': '',
      if (i == null) 'createdAt': todayStr(),
      // Stage 3: a state set by hand is an event too (R5, appended).
      if (i != null && (state != i.state || carId != i.carId))
        'history': [
          ...i.history,
          ...handEvents(
            i,
            // Setting Fitted by hand is a fitting, leaving it a taking off,
            // so the history and "fitted on" read the same as Fit/Take off.
            act: state == 'Fitted'
                ? 'fitted'
                : i.fitted
                ? 'removed'
                : 'state',
            date: when,
            state: state == 'Fitted' ? '' : state,
            car: state == 'Fitted' || !i.fitted ? carId : i.carId,
          ),
        ],
    }, id: i?.id);
    if (!mounted || !linkSaved(context, r)) return;
    if (i != null &&
        i.slot.isNotEmpty &&
        (state != 'Fitted' || carId != i.carId)) {
      st.unfitItem(i, state: state, toWorkshop: carId.isEmpty, history: false);
    }
    // The parts on it go where it goes (an engine sold with its
    // alternator, moved to another car with it).
    if (i != null && (state != i.state || carId != i.carId)) {
      st.carryPartsOn(i, state: state, car: carId);
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final i = x == null ? null : st.item(x!.id) ?? x;
    final buy = i == null ? null : purchaseOf(st, i);
    final slot = i == null || !i.fitted
        ? null
        : st.buildOf(i.carId).where((b) => b.id == i.slot).firstOrNull;
    return Scaffold(
      appBar: AppBar(
        title: Text(i == null ? 'New part' : 'Part'),
        actions: [
          if (i != null)
            IconButton(
              tooltip: 'Move to the shelf',
              icon: const Icon(Icons.inventory_2_outlined),
              onPressed: () async {
                final why = st.whyNotToShelf(i);
                if (why.isNotEmpty) {
                  return snack(context, 'Cannot move to the shelf: $why.');
                }
                if (!await confirm(
                  context,
                  'Move to the shelf?',
                  'A consumable or tool, not a part: ${i.name} becomes a '
                      'shelf item with the same purchase.',
                )) {
                  return;
                }
                final no = await st.moveItemToShelf(
                  i,
                  kind: shelfKindOf(i.name),
                );
                if (!context.mounted) return;
                if (no.isNotEmpty) {
                  return snack(context, 'Not moved: $no.');
                }
                Navigator.pop(context);
              },
            ),
          if (i != null)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirm(
                  context,
                  'Delete ${i.name}?',
                  'Only this record goes. Its purchase stays in the costs. '
                      'If it was sold or lost, set that state instead and '
                      'keep its history.',
                )) {
                  return;
                }
                // Stage 3: strict link check on the server (doc 31).
                final kept = await st.deleteItemChecked(i);
                if (!context.mounted) return;
                if (kept.isNotEmpty) {
                  if (i.fitted &&
                      await confirm(
                        context,
                        'Not deleted: ${i.name} is fitted',
                        'Was it fitted by mistake? Put it back in the spares '
                            'instead. Its fitting is cancelled in its '
                            'history. To delete it after that, tap the bin '
                            'again.',
                        ok: 'Back to spares',
                      )) {
                    await st.undoFit(i);
                    if (context.mounted) Navigator.pop(context);
                    return;
                  }
                  if (!context.mounted) return;
                  return snack(context, 'Kept: ${kept.join('; ')}.');
                }
                Navigator.pop(context);
              },
            ),
          TextButton(onPressed: () => _save(st), child: const Text('Save')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          tf(name, 'Part', autofocus: i == null),
          tf(partNo, 'Part number'),
          tf(brand, 'Manufacturer (optional)'),
          const Text('State'),
          const SizedBox(height: 6),
          ChoiceRow(itemStates, state, (v) => setState(() => state = v)),
          DropdownButtonFormField<String>(
            initialValue: st.car(carId) == null ? '' : carId,
            decoration: const InputDecoration(labelText: 'Where'),
            items: [
              const DropdownMenuItem(value: '', child: Text('The workshop')),
              for (final c in st.cars)
                DropdownMenuItem(value: c.id, child: Text(c.title)),
            ],
            onChanged: (v) => setState(() => carId = v ?? ''),
          ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.place_outlined),
            title: Text(
              loc.isEmpty ? 'Location on the car (optional)' : locText(loc),
            ),
            subtitle: const Text('From a fixed list, for finding it later'),
            onTap: () async {
              final l = await pickLocation(
                context,
                initial: loc,
                name: name.text,
              );
              if (l != null) setState(() => loc = l);
            },
          ),
          tf(location, 'Where it is kept', help: 'e.g. Workshop shelf B'),
          SwitchListTile(
            key: const ValueKey('item-unsure'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Not sure, check'),
            subtitle: const Text(
              'For a record you are not certain of yet, e.g. "probably '
              'kept, check at home"',
            ),
            value: unsure,
            onChanged: (v) => setState(() => unsure = v),
          ),
          tf(note, 'Note', lines: 3),
          if (i != null) ...[
            // In words, not only icons in the top bar (owner 2026-12-15
            // could not find the merge icon).
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.call_merge),
                  label: const Text('Recorded twice? Merge…'),
                  onPressed: () => mergeItemDialog(context, st, i),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.call_split),
                  label: const Text('Split into pieces…'),
                  onPressed: () => splitItemDialog(context, st, i),
                ),
              ],
            ),
            const SectionTitle('Fitted'),
            // On an engine, gearbox or axle (owner 2026-12-15).
            if (i.fitted && i.on.isNotEmpty)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.precision_manufacturing_outlined),
                title: Text(
                  'On ${st.item(i.on)?.name ?? 'a part no longer recorded'}',
                ),
                subtitle: Text(
                  [
                    switch (st.item(i.on)) {
                      final a?
                          when onCarNow(a, {
                            for (final x in st.items) x.id: x,
                          }) =>
                        'on ${st.car(a.carId)?.title ?? 'a car'}',
                      final a? =>
                        '${a.state.toLowerCase()}, '
                            '${st.car(a.carId)?.title ?? 'the workshop'}: '
                            'not a spare, not on the car',
                      null => '',
                    },
                    if (fitDateOf(st, i).isNotEmpty)
                      'fitted ${fmtD(fitDateOf(st, i))}',
                  ].where((s) => s.isNotEmpty).join(' · '),
                ),
                trailing: TextButton(
                  onPressed: () async {
                    final w = await askWhen(
                      context,
                      st,
                      i,
                      'When was it taken off?',
                    );
                    if (w == null || !context.mounted) return;
                    await st.unfitItem(i, state: 'In stock', date: w);
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: const Text('Take off'),
                ),
              )
            // Fitted with or without a build sheet position (parts first,
            // v0.26.0: most fits have only a location). Owner 2026-12-15.
            else if (i.fitted)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.build_circle_outlined),
                title: Text(
                  [
                    st.car(i.carId)?.title ?? 'A car',
                    if (slot != null) slot.name,
                  ].join(': '),
                ),
                subtitle: Text(
                  [
                    if (locText(st.locOfItem(i)) case final l when l.isNotEmpty)
                      l,
                    if (fitDateOf(st, i).isNotEmpty)
                      'fitted ${fmtD(fitDateOf(st, i))}',
                  ].join(' · '),
                ),
                trailing: TextButton(
                  onPressed: () async {
                    final w = await askWhen(
                      context,
                      st,
                      i,
                      'When was it taken off?',
                    );
                    if (w == null || !context.mounted) return;
                    await st.unfitItem(i, date: w);
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: const Text('Take off'),
                ),
              )
            else if (state == 'Fitted')
              const Text(
                'Save to record it as fitted; you will be asked when.',
                style: TextStyle(color: PL.muted),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.build_circle_outlined),
                    label: const Text('Fit to a car…'),
                    onPressed: () async {
                      final car = await pickCar(context, st);
                      if (car == null || !context.mounted) return;
                      var loc = i.loc;
                      if (loc.isEmpty) {
                        final l = await pickLocation(context, name: i.name);
                        if (l == null || !context.mounted) return;
                        loc = l;
                      }
                      final w = await askWhen(
                        context,
                        st,
                        i,
                        'When was it fitted?',
                      );
                      if (w == null || !context.mounted) return;
                      final s = await st.fitItem(
                        i,
                        car.id,
                        null,
                        loc: loc,
                        date: w,
                      );
                      if (context.mounted && s != SyncState.failed) {
                        Navigator.pop(context);
                      }
                    },
                  ),
                  if (!goneStates.contains(i.state))
                    OutlinedButton.icon(
                      key: const ValueKey('fit-onto-part'),
                      icon: const Icon(Icons.precision_manufacturing_outlined),
                      label: const Text('Fit onto an engine or other part…'),
                      onPressed: () async {
                        final a = await pickAssembly(context, st, i);
                        if (a == null || !context.mounted) return;
                        final w = await askWhen(
                          context,
                          st,
                          i,
                          'When was it fitted?',
                        );
                        if (w == null || !context.mounted) return;
                        final s = await st.fitItemOn(i, a, date: w);
                        if (context.mounted && s != SyncState.failed) {
                          Navigator.pop(context);
                        }
                      },
                    ),
                ],
              ),
            if (i.fitted)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.edit_calendar_outlined),
                  label: Text(
                    fitDateOf(st, i).isEmpty
                        ? 'Fitted date not known: set it…'
                        : 'Change fitted date (${fmtD(fitDateOf(st, i))})…',
                  ),
                  onPressed: () async {
                    final w = await askWhen(
                      context,
                      st,
                      i,
                      'When was it fitted?',
                      current: fitDateOf(st, i),
                    );
                    if (w == null || !context.mounted) return;
                    if (lastFitId(i).isNotEmpty) {
                      await st.redatePartEvent(i, lastFitId(i), w);
                    } else {
                      // Fitted before part history existed: record it now.
                      await st.recordFitDate(i, w);
                    }
                  },
                ),
              ),
            ..._linksSection(context, st, i),
            ..._partsOnIt(context, st, i),
            ..._photosOf(context, st, i),
            const SectionTitle('Purchase'),
            if (buy != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.receipt_long_outlined),
                title: Text(buy.item),
                subtitle: Text(
                  [
                    i.costCar == garageLedger
                        ? 'Garage cost'
                        : st.car(i.costCar)?.title ?? '',
                    fmtD(buy.tarih),
                    amt(buy.tutar, buy.pb),
                    if (i.unitCost != null)
                      'this part: ${amt(i.unitCost, i.pb)} (a share, not '
                          'added to totals)'
                    else if (buy.tutar != null &&
                        st.items
                                .where(
                                  (x) =>
                                      x.costCar == i.costCar &&
                                      x.cost == i.cost,
                                )
                                .length >
                            1)
                      'this part: about ${amt(pieceShare(i, st.items, buy.tutar!.toDouble()), buy.pb)} '
                          '(an equal share)',
                    if (i.alloc.isNotEmpty)
                      'share carried by ${_jobName(st, i.alloc)}',
                  ].where((s) => s.isNotEmpty).join(' · '),
                ),
                trailing: TextButton(
                  onPressed: () async {
                    final r = await st.linkItemToCost(i, '', '');
                    if (context.mounted) linkSaved(context, r);
                  },
                  child: const Text('Unlink'),
                ),
              )
            else ...[
              if (i.cost.isNotEmpty)
                const Text(
                  'Linked to a purchase that is no longer in the costs.',
                  style: TextStyle(color: PL.orange),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.link),
                  label: const Text('Link a purchase…'),
                  onPressed: () async {
                    final p = await pickPurchase(context, st, near: i.name);
                    if (p == null) return;
                    final (car, c) = p;
                    final n =
                        (st.items
                            .where((x) => x.costCar == car && x.cost == c.id)
                            .length +
                        1);
                    final r = await st.linkItemToCost(
                      i,
                      car,
                      c.id,
                      unitCost: c.tutar == null
                          ? null
                          : (c.tutar! / n * 100).round() / 100,
                      pb: c.pb,
                    );
                    if (context.mounted) linkSaved(context, r);
                  },
                ),
              ),
            ],
            ..._historyOf(st, i),
          ],
        ],
      ),
    );
  }
}

/// The parts fitted on [a] (an engine, gearbox or axle; owner
/// 2026-12-15), and a way to fit another one onto it.
List<Widget> _partsOnIt(BuildContext context, Store st, Item a) {
  final on = partsOn(a.id, st.items)
    ..sort((x, y) => naturalCompare(x.name, y.name));
  // Only engines, gearboxes, axles… or what already has parts on it.
  if (on.isEmpty && !looksLikeAssembly(a.name)) return const [];
  return [
    SectionTitle(on.isEmpty ? 'Parts on it' : 'Parts on it (${on.length})'),
    if (on.isNotEmpty)
      Text(
        onCarNow(a, {for (final x in st.items) x.id: x})
            ? 'They are on the car with it, and come off with it.'
            : 'Not spares: they go onto the car with it, in one step.',
        style: const TextStyle(color: PL.muted, fontSize: 12),
      ),
    for (final g in groupItems(on))
      if (g.length == 1) ItemTile(g.single) else ItemGroupTile(g),
    if (!goneStates.contains(a.state))
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const ValueKey('fit-part-onto-this'),
          icon: const Icon(Icons.add),
          label: Text(
            on.isEmpty
                ? 'Fit a part onto it (for an engine, gearbox, axle…)'
                : 'Fit another part onto it',
          ),
          onPressed: () async {
            final stock = [
              for (final x in st.items)
                if ((x.inStock || x.state == 'Ordered') &&
                    whyNotFitOn(x, a, st.items).isEmpty)
                  x,
            ];
            final got = await pickPartGroupOrName(context, st, stock);
            if (got == null || !context.mounted) return;
            final Item part;
            if (got is AddNew) {
              final data = {
                'name': got.name,
                'carId': a.carId,
                'state': 'In stock',
                'src': 'assembly',
                'createdAt': todayStr(),
              };
              final r = await st.saveItemChecked(data);
              if (!context.mounted || !linkSaved(context, r)) return;
              part = Item(r.id, data);
            } else {
              part = (got as List<Item>).first;
            }
            final w = await askWhen(context, st, part, 'When was it fitted?');
            if (w == null || !context.mounted) return;
            await st.fitItemOn(part, a, date: w);
          },
        ),
      ),
  ];
}

/// Picks the part [part] is fitted onto (an engine, gearbox, axle…), or
/// adds it by name, in the workshop for [part]'s car, when it has no
/// record yet. Parts that already carry others come first.
Future<Item?> pickAssembly(BuildContext context, Store st, Item part) async {
  final carrying = {for (final i in st.items) i.on};
  final list =
      [
        for (final i in st.items)
          if (whyNotFitOn(part, i, st.items).isEmpty) i,
      ]..sort((a, b) {
        final c = (carrying.contains(a.id) ? 0 : 1).compareTo(
          carrying.contains(b.id) ? 0 : 1,
        );
        return c != 0 ? c : naturalCompare(a.name, b.name);
      });
  final got = await showDialog<Object>(
    context: context,
    builder: (d) => _SearchPick<Item>(
      title: 'Fitted onto which part?',
      items: list,
      text: (i) => [i.name, i.partNo, i.brand],
      addLabel: (q) => 'Add “$q” (e.g. an engine, no purchase)',
      tile: (i) => ListTile(
        dense: true,
        title: Text(i.name),
        subtitle: Text(
          [
            i.state,
            st.car(i.carId)?.title ?? 'Workshop',
            if (partsOn(i.id, st.items).isNotEmpty)
              '${partsOn(i.id, st.items).length} part(s) on it',
          ].join(' · '),
        ),
        onTap: () => Navigator.pop(d, i),
      ),
    ),
  );
  if (got is Item) return got;
  if (got is! AddNew || !context.mounted) return null;
  final data = {
    'name': got.name,
    'carId': part.carId,
    'state': 'In stock',
    'src': 'assembly',
    'createdAt': todayStr(),
  };
  final r = await st.saveItemChecked(data);
  if (!context.mounted || !linkSaved(context, r)) return null;
  return Item(r.id, data);
}

/// The Work done record [id] by title, on any car.
String _jobName(Store st, String id) {
  for (final c in st.cars) {
    for (final j in st.jobsOf(c.id)) {
      if (j.id == id) return '“${j.title}” (${c.title})';
    }
  }
  return 'a Work done record';
}

/// The part's history (Stage 3, R5): every event as entered, in date
/// order, undone ones struck through. Read only.
List<Widget> _historyOf(Store st, Item i) {
  if (i.history.isEmpty) return const [];
  final live = {for (final e in effectiveEvents(i.history)) e.id};
  final all = [for (final (k, m) in i.history.indexed) PartEvent(m, k)]
    ..sort((a, b) {
      final c = periodStart(a.date).compareTo(periodStart(b.date));
      return c != 0 ? c : a.seq.compareTo(b.seq);
    });
  final cur = currentState(i.history);
  String carName(String c) => st.car(c)?.title ?? c;
  String slotName(String c, String s) =>
      st.buildOf(c).where((b) => b.id == s).firstOrNull?.name ?? '';
  String jobTitle(String c, String j) =>
      st.jobsOf(c).where((x) => x.id == j).firstOrNull?.title ??
      // Carried off with an engine to the workshop: the job is on a car.
      [
        for (final k in st.cars)
          for (final x in st.jobsOf(k.id))
            if (x.id == j) x.title,
      ].firstOrNull ??
      '';
  return [
    const SectionTitle('History'),
    if (cur.uncertain)
      const Text(
        'Order uncertain: two events fall in the same period with dates of '
        'different precision. The state was left as it was; make a date '
        'exact to settle it.',
        style: TextStyle(color: PL.orange, fontSize: 12),
      ),
    for (final e in all)
      if (e.act != 'reversed')
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Icon(switch (e.act) {
            'fitted' => Icons.build_circle_outlined,
            'removed' => Icons.output,
            'carried' => Icons.precision_manufacturing_outlined,
            'baseline' => Icons.flag_outlined,
            _ => Icons.edit_note,
          }, size: 20),
          title: Text(
            eventLine(
              e,
              carName,
              slotName,
              itemName: (id) =>
                  st.item(id)?.name ?? 'a part no longer recorded',
            ),
            style: live.contains(e.id)
                ? null
                : const TextStyle(
                    decoration: TextDecoration.lineThrough,
                    color: PL.muted,
                  ),
          ),
          subtitle: Text(
            [
              e.date.isEmpty ? 'date not known' : fmtD(e.date),
              if (e.job.isNotEmpty) jobTitle(e.car, e.job),
              if (!live.contains(e.id)) 'undone',
            ].where((s) => s.isNotEmpty).join(' · '),
          ),
        ),
  ];
}

/// Photos that show this physical part, and a button to add one straight
/// onto it (owner 2026-12-17: no need to add first and tag later).
List<Widget> _photosOf(BuildContext context, Store st, Item i) {
  final ph = [
    for (final c in st.cars)
      for (final p in st.photosOf(c.id))
        if (p.parts.contains(i.id)) (c, p),
  ];
  return [
    SectionTitle('Photos (${ph.length})'),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        key: const Key('add-spare-photo'),
        icon: const Icon(Icons.add_a_photo_outlined),
        label: const Text('Add a photo'),
        onPressed: () => addSparePhoto(context, st, i),
      ),
    ),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (c, p) in ph)
          Tooltip(
            message: '${p.roleFor(i.id)} · ${fmtD(p.when)}',
            child: PhotoTile(
              p,
              onTap: () => openPage(context, PhotoPage(car: c, photo: p)),
            ),
          ),
      ],
    ),
  ];
}

/// Picks a build sheet position of [car] (physical parts only).
Future<BuildItem?> pickBuildPosition(
  BuildContext context,
  Store st,
  Car car, {
  String? title,
}) {
  final list = st.buildOf(car.id).where((b) => b.isPart).toList()
    ..sort(
      (a, b) => '${a.system}${a.unit}${a.name}'.compareTo(
        '${b.system}${b.unit}${b.name}',
      ),
    );
  return showDialog<BuildItem>(
    context: context,
    builder: (d) => _SearchPick<BuildItem>(
      title: title ?? 'Which position on ${car.title}?',
      items: list,
      text: (b) => [b.name, b.unit, b.system, b.number],
      tile: (b) => ListTile(
        dense: true,
        title: Text(b.name),
        subtitle: Text(
          [b.system, b.unit].where((s) => s.isNotEmpty).join(' · '),
        ),
        onTap: () => Navigator.pop(d, b),
      ),
    ),
  );
}

/// Picks a build sheet position of [car], or (last line) a typed name of
/// a part not on the build sheet: a [BuildItem] or an [AddNew].
Future<Object?> pickPartOff(
  BuildContext context,
  Store st,
  Car car, {
  Set<String> exclude = const {},
}) {
  final list = [
    for (final o in takeOffChoices(st, car, exclude: exclude))
      if (o.item != null) o,
  ];
  return showDialog<Object>(
    context: context,
    builder: (d) => _SearchPick<TakeOff>(
      title: 'Which part came off ${car.title}?',
      items: list,
      // Parts only, by their own name (owner 2026-12-08); the location and
      // fitted date help tell identical ones apart.
      text: (o) => [
        o.item!.name,
        o.item!.partNo,
        o.item!.brand,
        locText(st.locOfItem(o.item!)),
        o.pos?.name ?? '',
      ],
      addLabel: (q) => 'Add “$q” (an old part with no record)',
      tile: (o) => ListTile(
        dense: true,
        title: Text(
          o.count > 1
              ? '${pieceBase(o.item!.name)} × ${o.count}'
              : o.item!.name,
        ),
        subtitle: Text(
          [
            if (locText(st.locOfItem(o.item!)) case final l when l.isNotEmpty)
              l
            else if (o.pos != null)
              o.pos!.name,
            if (fittedOn(o.item!).isNotEmpty)
              'fitted ${fmtD(fittedOn(o.item!))}',
          ].join(' · '),
        ),
        onTap: () => Navigator.pop(d, o),
      ),
    ),
  );
}

/// One line of the Taken off picker: a recorded part on the car (one of
/// [count] identical pieces, at [pos] if it has one), or a build sheet
/// position with no recorded part ([item] null).
class TakeOff {
  final BuildItem? pos;
  final Item? item;
  final int count;
  const TakeOff(this.pos, this.item, [this.count = 1]);
}

/// What can come off [car]: its fitted parts (identical pieces at the same
/// position grouped), then positions holding no recorded part. Parts in
/// [exclude] (fitted on the Work done being edited) are left out.
List<TakeOff> takeOffChoices(
  Store st,
  Car car, {
  Set<String> exclude = const {},
}) {
  final positions = st.buildOf(car.id).where((b) => b.isPart).toList()
    ..sort(
      (a, b) => '${a.system}${a.unit}${a.name}'.compareTo(
        '${b.system}${b.unit}${b.name}',
      ),
    );
  final parts = <TakeOff>[];
  final empty = <TakeOff>[];
  final placed = <String>{};
  for (final b in positions) {
    final on = [
      for (final id in b.items)
        if (st.item(id) case final i? when i.fitted) i,
    ];
    placed.addAll(on.map((i) => i.id));
    final here = [
      for (final i in on)
        if (!exclude.contains(i.id)) i,
    ];
    for (final g in groupItems(here)) {
      parts.add(TakeOff(b, g.first, g.length));
    }
    if (here.isEmpty) empty.add(TakeOff(b, null));
  }
  final byId = {for (final i in st.items) i.id: i};
  final loose = [
    for (final i in st.itemsOf(car.id))
      if (onCarNow(i, byId) &&
          !placed.contains(i.id) &&
          !exclude.contains(i.id))
        i,
  ];
  for (final g in groupItems(loose)) {
    parts.add(TakeOff(null, g.first, g.length));
  }
  return [...parts, ...empty];
}

/// Picks a group of identical pieces from [stock], or (last line) a typed
/// name of a new part: a `List<Item>` or an [AddNew].
Future<Object?> pickPartGroupOrName(
  BuildContext context,
  Store st,
  List<Item> stock, {
  List<Item> onCar = const [],
}) {
  // Parts already on the car come first, as their own groups (owner
  // 2026-12-24: fitted spindles could not be put in a Work done).
  final groups = [...groupItems(onCar), ...groupItems(stock)];
  return showDialog<Object>(
    context: context,
    builder: (d) => _SearchPick<List<Item>>(
      title: 'Which part was fitted?',
      items: groups,
      text: (g) => [g.first.name, g.first.partNo, g.first.brand],
      addLabel: (q) => 'Add “$q” (a new part, no purchase)',
      tile: (g) => ListTile(
        dense: true,
        title: Text('${groupName(g)}${g.length > 1 ? ' × ${g.length}' : ''}'),
        subtitle: Text(
          [
            g.first.partNo,
            if (g.first.fitted)
              _where(st, g.first)
            else
              st.car(g.first.carId)?.title ?? 'Workshop',
            if (g.first.fitted) 'already fitted',
          ].where((s) => s.isNotEmpty).join(' · '),
        ),
        onTap: () => Navigator.pop(d, g),
      ),
    ),
  );
}

/// Picks what a planned job needs (owner 2026-12-20: parts could not be
/// linked on a wishlist item): one search over parts in hand or ordered
/// (this car and the workshop first, then other cars) and shelf items;
/// the last line names a part still to buy or find. Returns a
/// `List<Item>` (a group of identical pieces), a [ShelfItem] or an
/// [AddNew].
Future<Object?> pickPartForWork(
  BuildContext context,
  Store st,
  String car, {
  Set<String> taken = const {},
}) {
  int rank(List<Item> g) => g.first.carId == car
      ? 0
      : g.first.carId.isEmpty
      ? 1
      : 2;
  final groups =
      groupItems([
        for (final i in st.items)
          if ((inHandStates.contains(i.state) || i.state == 'Ordered') &&
              !taken.contains(i.id))
            i,
      ])..sort((a, b) {
        final d = rank(a) - rank(b);
        return d != 0 ? d : groupName(a).compareTo(groupName(b));
      });
  final shelf = [
    for (final x in st.shelf)
      if (!x.isUsedUp) x,
  ];
  return showDialog<Object>(
    context: context,
    builder: (d) => _SearchPick<Object>(
      title: 'Which part?',
      items: [...groups, ...shelf],
      text: (o) => o is List<Item>
          ? [o.first.name, o.first.partNo, o.first.brand, o.first.note]
          : [(o as ShelfItem).name, 'shelf'],
      addLabel: (q) => 'Add “$q” (a part still to buy or find)',
      tile: (o) {
        if (o is ShelfItem) {
          return ListTile(
            dense: true,
            leading: const Icon(Icons.inventory_2_outlined, size: 20),
            title: Text(o.name),
            subtitle: const Text('On the shelf'),
            onTap: () => Navigator.pop(d, o),
          );
        }
        final g = o as List<Item>;
        return ListTile(
          dense: true,
          leading: const Icon(Icons.build_outlined, size: 20),
          title: Text('${groupName(g)}${g.length > 1 ? ' × ${g.length}' : ''}'),
          subtitle: Text(
            [
              g.first.partNo,
              g.first.carId.isEmpty
                  ? 'Workshop'
                  : st.car(g.first.carId)?.title ?? '',
              groupCounts(g),
            ].where((s) => s.isNotEmpty).join(' · '),
          ),
          onTap: () => Navigator.pop(d, g),
        );
      },
    ),
  );
}

/// Picks a purchase from any car's costs, newest first.
Future<(String, Cost)?> pickPurchase(
  BuildContext context,
  Store st, {
  String near = '',
}) {
  final list = [
    for (final c in st.cars)
      for (final x in st.costsOf(c.id))
        if (x.type != CostType.purchase && x.inv != 'none') (c.id, x),
  ]..sort((a, b) => b.$2.tarih.compareTo(a.$2.tarih));
  return showDialog<(String, Cost)>(
    context: context,
    builder: (d) => _SearchPick<(String, Cost)>(
      title: 'Which purchase?',
      initial: nameWithoutQty(near).split(' ').first,
      items: list,
      text: (p) => [p.$2.item, p.$2.tarih, st.car(p.$1)?.title ?? ''],
      tile: (p) => ListTile(
        dense: true,
        title: Text(p.$2.item),
        subtitle: Text(
          '${st.car(p.$1)?.title ?? ''} · ${fmtD(p.$2.tarih)} · '
          '${amt(p.$2.tutar, p.$2.pb)}',
        ),
        onTap: () => Navigator.pop(d, p),
      ),
    ),
  );
}

/// How well spare [i] matches build position [pos]: shared words of the
/// name, then the same group of the car. Higher first.
int stockScore(Item i, BuildItem pos, Store st) {
  Set<String> words(String t) => {
    for (final w in t.toLowerCase().split(RegExp(r'[^a-z0-9ğüşöçı]+')))
      if (w.length > 2) w,
  };
  final shared = words(pos.name).intersection(words('${i.name} ${i.note}'));
  final l = st.locOfItem(i);
  return shared.length * 10 +
      (l['sys'] == pos.system ? 3 : 0) +
      (i.partNo.isNotEmpty && pos.number.contains(i.partNo) ? 50 : 0);
}

/// Picks a spare to fit at [pos] on [car] (owner 2026-12-15: the old list
/// had no search and too little to tell parts apart). Search by name,
/// number, maker, where it is kept or note; best matches first; each line
/// says number, maker, where it is and how many there are.
Future<Item?> pickStockFor(
  BuildContext context,
  Store st,
  Car car,
  BuildItem pos, {
  bool fittedToo = false,
}) => pickStockGroupFor(
  context,
  st,
  car,
  pos,
  fittedToo: fittedToo,
).then((g) => g?.first);

/// As [pickStockFor], but returns every piece of the picked group, so
/// identical spares can go on a line together (owner 2026-12-16: three
/// spare rims, only Rim #1 could be linked). Pieces already on [pos] are
/// left out.
Future<List<Item>?> pickStockGroupFor(
  BuildContext context,
  Store st,
  Car car,
  BuildItem pos, {
  bool fittedToo = false,
}) {
  final stock = [
    for (final i in st.items)
      if (i.inStock &&
          (i.carId.isEmpty || i.carId == car.id) &&
          !pos.items.contains(i.id))
        i,
  ];
  int order(List<Item> a, List<Item> b) {
    final d = stockScore(b.first, pos, st) - stockScore(a.first, pos, st);
    return d != 0 ? d : groupName(a).compareTo(groupName(b));
  }

  // Parts already fitted to this car but on no line (owner 2026-12-15:
  // tyres 1 and 2 fitted, yet the list offered only spare tyre 3).
  final loose = fittedToo ? groupItems(looseOnCar(st, car.id)) : <List<Item>>[];
  final groups = [...loose..sort(order), ...groupItems(stock)..sort(order)];
  return showDialog<List<Item>>(
    context: context,
    builder: (d) => _SearchPick<List<Item>>(
      title: 'Which part goes on ${pos.name}?',
      items: groups,
      text: (g) => [
        groupName(g),
        g.first.partNo,
        g.first.brand,
        g.first.location,
        g.first.note,
        locText(st.locOfItem(g.first)),
        st.car(g.first.carId)?.title ?? 'Workshop',
      ],
      tile: (g) {
        final i = g.first;
        final good = stockScore(i, pos, st) >= 10;
        final onCar = i.fitted;
        return ListTile(
          dense: true,
          leading: Icon(
            good ? Icons.star_outline : Icons.inventory_2_outlined,
            color: good ? PL.yellow : PL.muted,
          ),
          title: Text('${groupName(g)}${g.length > 1 ? ' × ${g.length}' : ''}'),
          subtitle: Text(
            [
              if (i.partNo.isNotEmpty) i.partNo,
              if (i.brand.isNotEmpty) i.brand,
              _where(st, i),
              if (i.location.isNotEmpty && !_where(st, i).contains(i.location))
                'kept: ${i.location}',
              if (i.unsure) 'not sure, check',
              if (onCar) 'already fitted, on no line',
            ].join(' · '),
          ),
          onTap: () => Navigator.pop(d, g),
        );
      },
    ),
  );
}

/// Parts fitted to [car] that sit on no build line and on no engine.
List<Item> looseOnCar(Store st, String car) => [
  for (final i in st.items)
    if (i.fitted && i.carId == car && i.slot.isEmpty && i.on.isEmpty) i,
];

/// What a search picker returns when the last line, "Add …", is tapped:
/// the typed name of something not in the list (owner, V-29).
class AddNew {
  final String name;
  const AddNew(this.name);
}

class _SearchPick<T> extends StatefulWidget {
  final String title;
  final String initial;
  final List<T> items;
  final List<String> Function(T) text;
  final Widget Function(T) tile;

  /// When set, the list ends with "Add “search” …": search first, add
  /// only when it is not there. Tapping it pops an [AddNew].
  final String Function(String q)? addLabel;
  const _SearchPick({
    required this.title,
    required this.items,
    required this.text,
    required this.tile,
    this.initial = '',
    this.addLabel,
  });
  @override
  State<_SearchPick<T>> createState() => _SearchPickState<T>();
}

class _SearchPickState<T> extends State<_SearchPick<T>> {
  late final q = TextEditingController(text: widget.initial);
  @override
  void dispose() {
    q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final x in widget.items)
        if (matchesQuery(q.text, widget.text(x))) x,
    ];
    final canAdd = widget.addLabel != null && q.text.trim().isNotEmpty;
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 480,
        height: 420,
        child: Column(
          children: [
            TextField(
              controller: q,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search',
              ),
              onChanged: (_) => setState(() {}),
            ),
            Expanded(
              child: shown.isEmpty && !canAdd
                  ? Center(
                      child: Text(
                        widget.addLabel == null
                            ? 'Nothing matches.'
                            : 'Type a name to search or add.',
                      ),
                    )
                  : ListView(
                      children: [
                        for (final x in shown.take(200)) widget.tile(x),
                        if (canAdd)
                          ListTile(
                            dense: true,
                            leading: const Icon(Icons.add, color: PL.yellow),
                            title: Text(widget.addLabel!(q.text.trim())),
                            onTap: () =>
                                Navigator.pop(context, AddNew(q.text.trim())),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}

/// Asks how many parts a purchase was and where they go, then creates
/// them. Returns true when created.
Future<bool> createPartsFromPurchase(
  BuildContext context,
  String costCar,
  Cost c,
) async {
  final st = StoreScope.of(context);
  final qty = TextEditingController(text: '${qtyFromText(c.item)}');
  final name = TextEditingController(text: nameWithoutQty(c.item));
  var carId = '';
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, set) {
        final n = int.tryParse(qty.text.trim()) ?? 0;
        return AlertDialog(
          title: const Text('Make parts from this purchase'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${c.item} · ${fmtD(c.tarih)} · ${amt(c.tutar, c.pb)}'),
                const SizedBox(height: 8),
                tf(name, 'Part name'),
                TextField(
                  controller: qty,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'How many'),
                  onChanged: (_) => set(() {}),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: carId,
                  decoration: const InputDecoration(labelText: 'Where'),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('The workshop'),
                    ),
                    for (final x in st.cars)
                      DropdownMenuItem(value: x.id, child: Text(x.title)),
                  ],
                  onChanged: (v) => set(() => carId = v ?? ''),
                ),
                const SizedBox(height: 8),
                if (n >= 1 && c.tutar != null)
                  Text(
                    '$n part(s), each with a share of '
                    '${amt((c.tutar! / n * 100).round() / 100, c.pb)}. The '
                    'cost total does not change.',
                    style: const TextStyle(color: PL.muted, fontSize: 12),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: n < 1 || n > 100 || name.text.trim().isEmpty
                  ? null
                  : () => Navigator.pop(d, true),
              child: Text('Make $n'),
            ),
          ],
        );
      },
    ),
  );
  final n = int.tryParse(qty.text.trim()) ?? 0;
  final nm = name.text.trim();
  qty.dispose();
  name.dispose();
  if (ok != true) return false;
  final rows = itemsFromPurchase(
    c,
    costCar,
    n,
    name: nm,
    carId: carId,
    today: todayStr(),
  );
  await st.addItems(
    rows,
    log: 'Parts: $n × $nm made from the purchase "${c.item}"',
  );
  return true;
}

/// Purchases not linked to any part and not marked "not a part".
class UnlinkedPurchasesPage extends StatelessWidget {
  final String carId; // opens filtered to this car ('' = all cars)
  const UnlinkedPurchasesPage({super.key, this.carId = ''});
  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final all = unlinkedPurchases(st.costs, st.items, jobsByCar: st.jobs)
      ..sort((a, b) => b.$2.tarih.compareTo(a.$2.tarih));
    return Scaffold(
      appBar: AppBar(title: Text('Purchases not linked (${all.length})')),
      body: Searchable(
        hint: 'Search purchases',
        // Filter by the car's id; the title is only the chip's label, so
        // two cars with the same title stay apart (BD-01).
        chips: [for (final c in st.cars) c.id],
        chipLabel: (id) => st.car(id)?.title ?? id,
        chip: carId,
        builder: (q, chip) {
          final shown = [
            for (final (car, c) in all)
              if ((chip.isEmpty || car == chip) &&
                  matchesQuery(q, [c.item, c.tarih, c.note]))
                (car, c),
          ];
          return ListView(
            padding: const EdgeInsets.only(bottom: 40),
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Text(
                  'Nothing is changed until you choose. Making parts or '
                  'marking "not a part" never changes the amounts or totals.',
                  style: TextStyle(color: PL.muted, fontSize: 12),
                ),
              ),
              for (final (car, c) in shown)
                ListTile(
                  title: Text(c.item),
                  subtitle: Text(
                    '${st.car(car)?.title ?? ''} · ${fmtD(c.tarih)} · '
                    '${amt(c.tutar, c.pb)}',
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) async {
                      switch (v) {
                        case 'make':
                          await createPartsFromPurchase(context, car, c);
                        case 'none':
                          st.setCostInv(car, c.id, 'none');
                        case 'shelf':
                          await openPage(
                            context,
                            ShelfEditor(preset: shelfPreset(car, c)),
                          );
                        case 'link':
                          final i = await _pickItem(context, st, c.item);
                          if (i == null) return;
                          final n =
                              st.items
                                  .where(
                                    (x) => x.costCar == car && x.cost == c.id,
                                  )
                                  .length +
                              1;
                          final r = await st.linkItemToCost(
                            i,
                            car,
                            c.id,
                            unitCost: c.tutar == null
                                ? null
                                : (c.tutar! / n * 100).round() / 100,
                            pb: c.pb,
                          );
                          if (context.mounted) linkSaved(context, r);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'make', child: Text('Make parts…')),
                      PopupMenuItem(
                        value: 'link',
                        child: Text('Link to a part I have…'),
                      ),
                      PopupMenuItem(
                        value: 'shelf',
                        child: Text('Put on the shelf (wax, fluid, tool…)'),
                      ),
                      PopupMenuItem(
                        value: 'none',
                        child: Text('Not a part (labour, shipping…)'),
                      ),
                    ],
                  ),
                ),
              if (shown.isEmpty) const Empty('Nothing left to sort.'),
            ],
          );
        },
      ),
    );
  }
}

/// A shelf item made from purchase [c] of car [car], linked to it.
Map<String, dynamic> shelfPreset(String car, Cost c) => {
  'name': nameWithoutQty(c.item),
  'kind': shelfKindOf(c.item),
  'note': 'Bought ${c.tarih}',
  'costCar': car,
  'cost': c.id,
};

Future<Item?> _pickItem(BuildContext context, Store st, String near) =>
    showDialog<Item>(
      context: context,
      builder: (d) => _SearchPick<Item>(
        title: 'Which part?',
        initial: nameWithoutQty(near).split(' ').first,
        items: st.items,
        text: (i) => [i.name, i.partNo, i.brand],
        tile: (i) => ListTile(
          dense: true,
          title: Text(i.name),
          subtitle: Text(_where(st, i)),
          onTap: () => Navigator.pop(d, i),
        ),
      ),
    );

/// Preview of copying the old spare parts into the inventory. Nothing is
/// written until you press Copy; it can be undone in Data checks.
class SpareCopyPage extends StatefulWidget {
  const SpareCopyPage({super.key});
  @override
  State<SpareCopyPage> createState() => _SpareCopyPageState();
}

class _SpareCopyPageState extends State<SpareCopyPage> {
  bool busy = false;
  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final list = sparesNotCopied(st.parts, st.items);
    final today = todayStr();
    return Scaffold(
      appBar: AppBar(title: const Text('Copy spare parts')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Each spare part of the old list becomes one inventory part with '
            'the same id. The old records are not changed or deleted; they '
            'stay as they are until you decide to clean them up. The copy is '
            'logged and can be undone in Settings › Data checks.',
            style: TextStyle(color: PL.muted),
          ),
          const SizedBox(height: 12),
          const SizedBox(height: 8),
          const Text(
            'Already recorded one by hand? Tap "Already there" and pick it: '
            'that entry is then done and is not copied.',
            style: TextStyle(color: PL.muted),
          ),
          for (final p in list)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              trailing: TextButton(
                onPressed: () async {
                  final i = await showDialog<Item>(
                    context: context,
                    builder: (d) => _SearchPick<Item>(
                      title: 'Which part is “${p.name}”?',
                      items: [...st.items],
                      text: (i) => [
                        i.name,
                        i.partNo,
                        i.brand,
                        st.car(i.carId)?.title ?? '',
                      ],
                      tile: (i) => ListTile(
                        dense: true,
                        title: Text(i.name),
                        subtitle: Text(
                          [
                            if (i.partNo.isNotEmpty) i.partNo,
                            i.state,
                            st.car(i.carId)?.title ?? 'Workshop',
                          ].join(' · '),
                        ),
                        onTap: () => Navigator.pop(d, i),
                      ),
                    ),
                  );
                  if (i == null || !context.mounted) return;
                  await st.matchSpare(p, i);
                },
                child: const Text('Already there'),
              ),
              title: Text(p.name),
              subtitle: Text(() {
                final m = spareToItem(p, today);
                return '${p.status} → ${m['state']} · '
                    '${st.car(p.carId)?.title ?? 'Workshop'}'
                    '${p.place.isEmpty ? '' : ' · ${p.place}'}';
              }()),
            ),
          if (list.isEmpty)
            const Empty('Every spare part is in the inventory.'),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy || list.isEmpty
                ? null
                : () async {
                    setState(() => busy = true);
                    final (s, clash) = await st.copySpareParts(list);
                    if (!context.mounted) return;
                    snack(
                      context,
                      s == SyncState.failed
                          ? 'Not copied: ${st.error}'
                          : 'Copied ${list.length - clash.length} part(s)'
                                '${clash.isEmpty ? '' : '; ${clash.length} '
                                          'were already in the inventory and '
                                          'left as they are'}.',
                    );
                    Navigator.pop(context);
                  },
            child: Text('Copy ${list.length} part(s)'),
          ),
        ],
      ),
    );
  }
}

/// Splits one part into pieces (owner 2026-12-15: a "Door handle, pair"
/// made from a purchase, then LH fitted and RH kept). The part keeps its
/// record as the first piece; the price share is divided.
Future<void> splitItemDialog(BuildContext context, Store st, Item i) async {
  final why = whyNotSplit(i);
  if (why.isNotEmpty) return snack(context, 'Cannot split: $why.');
  var n = 2;
  var ctrls = [
    for (final s in splitNames(i.name, n)) TextEditingController(text: s),
  ];
  final names = await showDialog<List<String>>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, set) {
        final shares = splitShares(i.unitCost, n);
        return AlertDialog(
          title: Text('Split ${i.name}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text('Into'),
                    IconButton(
                      tooltip: 'Fewer',
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: n <= 2
                          ? null
                          : () => set(() {
                              n--;
                              ctrls.removeLast().dispose();
                            }),
                    ),
                    Text('$n pieces'),
                    IconButton(
                      tooltip: 'More',
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: n >= 20
                          ? null
                          : () => set(() {
                              n++;
                              final s = splitNames(i.name, n);
                              ctrls = [
                                for (var k = 0; k < n; k++)
                                  k < ctrls.length
                                      ? ctrls[k]
                                      : TextEditingController(text: s[k]),
                              ];
                            }),
                    ),
                  ],
                ),
                for (var k = 0; k < n; k++)
                  TextField(
                    controller: ctrls[k],
                    decoration: InputDecoration(
                      labelText: 'Piece ${k + 1}',
                      helperText: shares[k] == null
                          ? null
                          : 'share ${amt(shares[k], i.pb)}',
                    ),
                  ),
                const SizedBox(height: 8),
                Text(
                  'Piece 1 keeps this record (photos, history, links). The '
                  'others are new, from the same purchase and in the same '
                  'place. Totals do not change.',
                  style: const TextStyle(color: PL.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                final v = [for (final c in ctrls) c.text.trim()];
                if (v.any((x) => x.isEmpty)) return;
                Navigator.pop(d, v);
              },
              child: Text('Split into $n'),
            ),
          ],
        );
      },
    ),
  );
  for (final c in ctrls) {
    c.dispose();
  }
  if (names == null || !context.mounted) return;
  final r = await st.splitItem(i, names);
  if (context.mounted && linkSaved(context, r)) Navigator.pop(context);
}

/// One part recorded twice (owner 2026-12-15: the Porsche battery as "Akü"
/// and "Battery"): pick the other record, choose which one stays, confirm.
Future<void> mergeItemDialog(BuildContext context, Store st, Item i) async {
  final word = pieceBase(i.name).split(' ').first;
  final other = await showDialog<Item>(
    context: context,
    builder: (d) => _SearchPick<Item>(
      title: 'Which record is the same part as “${i.name}”?',
      initial: word,
      items: [
        for (final x in st.items)
          if (x.id != i.id) x,
      ],
      text: (x) => [x.name, x.partNo, x.brand, st.car(x.carId)?.title ?? ''],
      tile: (x) => ListTile(
        dense: true,
        title: Text(x.name),
        subtitle: Text(
          [
            x.state,
            st.car(x.carId)?.title ?? 'Workshop',
            if (x.cost.isNotEmpty) 'from a purchase',
          ].join(' · '),
        ),
        onTap: () => Navigator.pop(d, x),
      ),
    ),
  );
  if (other == null || !context.mounted) return;
  // The fitted one, else the one with a purchase, else this one, stays.
  var keep = other.fitted && !i.fitted
      ? other
      : (i.cost.isEmpty && other.cost.isNotEmpty && !i.fitted ? other : i);
  String about(Item x) {
    final buy = purchaseOf(st, x);
    final photos = [
      for (final c in st.cars)
        for (final p in st.photosOf(c.id))
          if (p.parts.contains(x.id)) p,
    ].length;
    return [
      '${x.state} · ${st.car(x.carId)?.title ?? 'Workshop'}',
      buy == null
          ? 'no purchase'
          : 'purchase: ${buy.item}, ${fmtD(buy.tarih)}, ${amt(buy.tutar, buy.pb)}',
      '$photos photo(s) · ${x.history.length} history event(s)',
    ].join('\n');
  }

  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, set) {
        final gone = keep.id == i.id ? other : i;
        final b1 = purchaseOf(st, keep), b2 = purchaseOf(st, gone);
        final twoBuys = b1 != null && b2 != null && b1.id != b2.id;
        return AlertDialog(
          title: const Text('Merge: one part recorded twice'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Keep which one?'),
                for (final x in [i, other])
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      keep.id == x.id
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                    ),
                    title: Text(x.name),
                    subtitle: Text(about(x)),
                    onTap: () => set(() => keep = x),
                  ),
                const SizedBox(height: 8),
                Text(
                  '“${gone.name}” is deleted. Its photos, history, Work done, '
                  'build sheet and planned work links move to “${keep.name}”. '
                  'This cannot be undone.',
                ),
                if (twoBuys) ...[
                  const SizedBox(height: 8),
                  Text(
                    'They come from two purchases (${b1.item} and ${b2.item}). '
                    'The part keeps the first one; no purchase is changed. If '
                    'you paid once, one of these costs is a duplicate: delete '
                    'it in Costs.',
                    style: const TextStyle(color: PL.orange),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Merge'),
            ),
          ],
        );
      },
    ),
  );
  if (ok != true || !context.mounted) return;
  final gone = keep.id == i.id ? other : i;
  final r = await st.mergeItems(keep, gone);
  if (context.mounted && linkSaved(context, r)) Navigator.pop(context);
}

/// Each purchase recorded both as a part and as a shelf item: keep one.
class PartShelfTwinsPage extends StatelessWidget {
  const PartShelfTwinsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final twins = partShelfTwins(st.items, st.shelf);
    return Scaffold(
      appBar: AppBar(title: const Text('Recorded twice')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Each of these was bought once but is recorded both as a part '
            'and on the shelf. Keep the one that fits: a part goes on a car '
            '(or is a spare for one); the shelf is for tools and things that '
            'get used up. The other record is deleted; the purchase stays.',
            style: TextStyle(color: PL.muted),
          ),
          for (final (i, x) in twins)
            Card(
              margin: const EdgeInsets.only(top: 12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      purchaseOf(st, i)?.item ?? i.name,
                      style: PL.heading(15),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Part: ${i.name} · ${i.state} · '
                      '${st.car(i.carId)?.title ?? 'Workshop'}',
                    ),
                    Text('Shelf: ${x.name} · ${x.kind}'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: () async {
                            if (!await confirm(
                              context,
                              'Keep the part?',
                              '“${x.name}” is deleted from the shelf. The '
                                  'part “${i.name}” stays.',
                            )) {
                              return;
                            }
                            st.deleteDoc(st.shelfRef, x.id);
                            st.setCostInv(i.costCar, i.cost, '');
                          },
                          child: const Text('Keep the part'),
                        ),
                        OutlinedButton(
                          onPressed: () async {
                            if (!await confirm(
                              context,
                              'Keep it on the shelf?',
                              'The part “${i.name}” is deleted. “${x.name}” '
                                  'stays on the shelf.',
                            )) {
                              return;
                            }
                            final kept = await st.deleteItemChecked(i);
                            if (!context.mounted) return;
                            if (kept.isNotEmpty) {
                              snack(context, 'Kept: ${kept.join('; ')}.');
                            }
                          },
                          child: const Text('Keep on the shelf'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          if (twins.isEmpty) const Empty('Nothing recorded twice.'),
        ],
      ),
    );
  }
}

/// When a part was fitted or taken off, asked every time (owner
/// 2026-12-15: "fitted today" was wrong for parts fitted long ago). The
/// purchase date is offered first when there is one. Null = cancelled;
/// '' = not known.
Future<String?> askWhen(
  BuildContext context,
  Store st,
  Item i,
  String title, {
  String current = '',
}) {
  final buy = purchaseOf(st, i);
  return pickHistDate(
    context,
    current,
    title: title,
    auto: buy == null || buy.tarih.isEmpty
        ? null
        : ('The purchase date (${fmtD(buy.tarih)})', () async => buy.tarih),
  );
}

/// When [i] was fitted, as far as it is known (owner 2026-12-15: the
/// windshield showed no date): its fitting event, else the Work done that
/// fitted it, else its build sheet position's installed date.
String fitDateOf(Store st, Item i) {
  final f = fittedOn(i);
  if (f.isNotEmpty) return f;
  for (final j in st.jobsOf(i.carId)) {
    if (j.parts.any((p) => p.item == i.id && p.act == 'fitted')) {
      return j.tarih;
    }
  }
  if (i.slot.isNotEmpty) {
    return st
            .buildOf(i.carId)
            .where((b) => b.id == i.slot)
            .firstOrNull
            ?.fittedOn ??
        '';
  }
  return '';
}

/// The car a photo of spare [i] is filed under: the car it is for, else
/// the car that paid for it, else the only car, else the owner picks.
Future<Car?> _photoCar(BuildContext context, Store st, Item i) async {
  final c = st.car(i.carId) ?? st.car(i.costCar);
  if (c != null) return c;
  if (st.cars.length == 1) return st.cars.first;
  if (st.cars.isEmpty) return null;
  return showDialog<Car>(
    context: context,
    builder: (d) => SimpleDialog(
      title: const Text('File the photo under which car?'),
      children: [
        for (final c in st.cars)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(d, c),
            child: Text(c.name),
          ),
      ],
    ),
  );
}

/// Adds a photo to spare [i]: from the camera, the phone gallery, or one
/// already in the app. It is tagged to the spare straight away.
Future<void> addSparePhoto(BuildContext context, Store st, Item i) async {
  final pick = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Take a photo'),
            onTap: () => Navigator.pop(c, 'camera'),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Choose from phone gallery'),
            onTap: () => Navigator.pop(c, 'gallery'),
          ),
          ListTile(
            key: const Key('spare-from-inbox'),
            leading: const Icon(Icons.inbox_outlined),
            title: const Text('Choose from photos in the app'),
            subtitle: const Text('Photo inbox and car photos'),
            onTap: () => Navigator.pop(c, 'inbox'),
          ),
          const SizedBox(height: 12),
        ],
      ),
    ),
  );
  if (pick == null || !context.mounted) return;
  final car = await _photoCar(context, st, i);
  if (car == null || !context.mounted) return;
  if (pick == 'inbox') {
    await openPage(
      context,
      PhotoInbox(car: car, tagFor: i.id, tagName: i.name, tagPart: true),
    );
    return;
  }
  await addPhoto(
    context,
    st,
    car,
    parts: [i.id],
    role: 'Condition',
    camera: pick == 'camera',
    many: pick == 'gallery',
  );
}

// ---------------- Links from the part's own page (owner 2026-12-20) ------

/// Where the part is linked (part lines, Work done, wishlist), and buttons
/// to link it from here: until now only the line, the Work done editor or
/// the wishlist item could make the link.
List<Widget> _linksSection(BuildContext context, Store st, Item i) {
  final l = linksOf(i, build: st.build, jobs: st.jobs, wish: st.wish);
  String carName(String id) => st.car(id)?.title ?? 'a car';
  final gone = goneStates.contains(i.state);
  // Its purchase is already in a Work done that does not list the part
  // (owner 2026-12-21: bushings "In stock" and "not linked anywhere",
  // yet their purchase is in "Rear sway bar bushings replacement").
  final paying = i.fitted || gone
      ? const <(String, Job)>[]
      : jobsPayingFor(i, st.jobs);
  final pieces = paying.isEmpty
      ? const <Item>[]
      : handPiecesOfPurchase(i, st.items, st.jobs);
  return [
    const SectionTitle('Linked to'),
    for (final (car, j) in paying)
      Card(
        key: ValueKey('item-paid-by-${j.id}'),
        margin: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Its purchase is in the Work done “${j.title}”'
                '${j.tarih.isEmpty ? '' : ' (${fmtD(j.tarih)})'}, but this '
                'part is not recorded there.',
              ),
              const SizedBox(height: 4),
              const Text(
                'Was it fitted by that work? Recording it marks the part '
                'fitted. Its money stays counted once, in that Work done.',
                style: TextStyle(color: PL.muted, fontSize: 12),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                key: ValueKey('item-fitted-by-${j.id}'),
                icon: const Icon(Icons.build_circle_outlined),
                label: Text(
                  pieces.length > 1
                      ? 'Yes, fitted by it (all ${pieces.length} pieces)…'
                      : 'Yes, fitted by it…',
                ),
                onPressed: () {
                  final c = st.car(car);
                  if (c == null) return;
                  openPage(context, JobEditor(car: c, job: j, fit: pieces));
                },
              ),
            ],
          ),
        ),
      ),
    if (l.lines.isEmpty && l.jobs.isEmpty && l.wishes.isEmpty && paying.isEmpty)
      Text(
        i.fitted
            ? 'Fitted, but on no part line, in no Work done and on no '
                  'wishlist item.'
            : 'Not linked anywhere: on no part line, in no Work done and '
                  'on no wishlist item.',
        key: const ValueKey('item-not-linked'),
        style: const TextStyle(color: PL.orange),
      ),
    for (final (car, b) in l.lines)
      ListTile(
        key: ValueKey('item-line-${b.id}'),
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.account_tree_outlined, size: 20),
        title: Text('Part line: ${b.name}'),
        subtitle: Text(
          [
            carName(car),
            if (b.system.isNotEmpty) b.system,
            b.place == 'Fitted' ? 'on the car' : 'off the car',
            if (!(i.fitted && i.slot == b.id)) 'linked as a spare',
          ].join(' · '),
        ),
        onTap: () {
          final c = st.car(car);
          if (c != null) {
            openPage(context, PartRecordPage(car: c, itemId: b.id));
          }
        },
        // Fitted parts leave their line by Take off; a linked spare by
        // Unlink.
        trailing: i.fitted && i.slot == b.id
            ? null
            : TextButton(
                key: ValueKey('item-unlink-${b.id}'),
                onPressed: () => st.unlinkSpare(i, car, b),
                child: const Text('Unlink'),
              ),
      ),
    for (final (car, j) in l.jobs)
      ListTile(
        key: ValueKey('item-job-${j.id}'),
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.handyman_outlined, size: 20),
        title: Text('Work done: ${j.title}'),
        subtitle: Text(
          [
            carName(car),
            if (j.tarih.isNotEmpty) fmtD(j.tarih),
            j.parts.any((p) => p.item == i.id && p.fitted)
                ? 'fitted'
                : 'taken off',
          ].join(' · '),
        ),
        onTap: () {
          final c = st.car(car);
          if (c != null) openPage(context, JobEditor(car: c, job: j));
        },
      ),
    for (final (car, w) in l.wishes)
      ListTile(
        key: ValueKey('item-wish-${w.id}'),
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.checklist, size: 20),
        title: Text('Wishlist: ${w.title}'),
        subtitle: Text('${carName(car)} · ${w.status}'),
        onTap: () {
          final c = st.car(car);
          if (c != null) openPage(context, WishEditor(car: c, item: w));
        },
      ),
    if (!gone)
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (!i.fitted)
              OutlinedButton.icon(
                key: const ValueKey('item-link-line'),
                icon: const Icon(Icons.link),
                label: const Text('Link to a part line…'),
                onPressed: () => linkItemToLine(context, st, i),
              ),
            if (i.inStock || (i.fitted && i.carId.isNotEmpty))
              OutlinedButton.icon(
                key: const ValueKey('item-add-job'),
                icon: const Icon(Icons.handyman_outlined),
                label: const Text('Add to a Work done…'),
                onPressed: () => addItemToJob(context, st, i),
              ),
            if (!i.fitted)
              OutlinedButton.icon(
                key: const ValueKey('item-add-wish'),
                icon: const Icon(Icons.checklist),
                label: const Text('Add to a wishlist item…'),
                onPressed: () => addItemToWish(context, st, i),
              ),
          ],
        ),
      ),
  ];
}

/// The car a part belongs with: its own, or (workshop part) one picked.
Future<Car?> _carFor(BuildContext context, Store st, Item i, String what) {
  final c = st.car(i.carId);
  if (c != null) return Future.value(c);
  return pickCar(context, st, title: what);
}

/// Files spare [i] under a part line of its car, as the Parts map's "Link
/// a spare I have…" does. A line that is on the car asks first: is this
/// the very part fitted there, or a spare for it?
///
/// From a group page, [pieces] are the identical spares not fitted: all of
/// them, or just one, go on the line.
Future<void> linkItemToLine(
  BuildContext context,
  Store st,
  Item i, {
  List<Item> pieces = const [],
}) async {
  final car = await _carFor(context, st, i, 'Part line of which car?');
  if (car == null || !context.mounted) return;
  final lines = [
    for (final b in st.buildOf(car.id))
      if (b.isPart && !b.items.contains(i.id)) b,
  ];
  if (lines.isEmpty) {
    return snack(context, '${car.title} has no part lines yet.');
  }
  lines.sort((a, b) {
    final d = stockScore(i, b, st) - stockScore(i, a, st);
    return d != 0 ? d : a.name.compareTo(b.name);
  });
  final pos = await showDialog<BuildItem>(
    context: context,
    builder: (d) => _SearchPick<BuildItem>(
      title: 'Link ${i.name} to which part line?',
      items: lines,
      text: (b) => [b.name, b.unit, b.system, b.number],
      tile: (b) {
        final good = stockScore(i, b, st) >= 10;
        return ListTile(
          dense: true,
          leading: Icon(
            good ? Icons.star_outline : Icons.account_tree_outlined,
            color: good ? PL.yellow : PL.muted,
          ),
          title: Text(b.name),
          subtitle: Text(
            [
              if (b.system.isNotEmpty) b.system,
              if (b.number.isNotEmpty) b.number,
              b.place == 'Fitted' ? 'on the car' : 'off the car',
            ].join(' · '),
          ),
          onTap: () => Navigator.pop(d, b),
        );
      },
    ),
  );
  if (pos == null || !context.mounted) return;
  final rest = [
    for (final p in pieces)
      if (!pos.items.contains(p.id) && (p.carId.isEmpty || p.carId == car.id))
        p,
  ];
  if (rest.length > 1) {
    final all = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Link all ${rest.length}?'),
        content: Text(
          '${groupName(rest)}: ${rest.length} identical spares are not on '
          '${pos.name} yet.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Just one'),
          ),
          FilledButton(
            key: const Key('link-all'),
            onPressed: () => Navigator.pop(d, true),
            child: Text('All ${rest.length}'),
          ),
        ],
      ),
    );
    if (all == null || !context.mounted) return;
    if (all) {
      for (final p in rest) {
        await st.linkSpare(p, car.id, pos);
      }
      return;
    }
    i = rest.first;
  }
  if (pos.place == 'Fitted' && i.inStock) {
    final fit = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('${pos.name} is on the car'),
        content: Text('Is ${i.name} the part fitted there, or a spare for it?'),
        actions: [
          TextButton(
            key: const ValueKey('line-as-spare'),
            onPressed: () => Navigator.pop(d, false),
            child: const Text('A spare for it'),
          ),
          FilledButton(
            key: const ValueKey('line-fitted'),
            onPressed: () => Navigator.pop(d, true),
            child: const Text('The one fitted'),
          ),
        ],
      ),
    );
    if (fit == null || !context.mounted) return;
    if (fit) {
      final w = await askWhen(context, st, i, 'When was it fitted?');
      if (w == null || !context.mounted) return;
      await st.fitItem(i, car.id, pos, date: w);
      return;
    }
  }
  await st.linkSpare(i, car.id, pos);
}

/// Records spare [i] as fitted by a Work done of its car: the Work done
/// editor opens with the part added, and saving it fits the part and puts
/// its share of the purchase on that work.
Future<void> addItemToJob(BuildContext context, Store st, Item i) async {
  final car = await _carFor(context, st, i, 'Work done on which car?');
  if (car == null || !context.mounted) return;
  // Work done that already has its purchase first (owner 2026-12-21).
  final paying = {
    for (final (_, j) in jobsPayingFor(i, {car.id: st.jobsOf(car.id)})) j.id,
  };
  final jobs = [...st.jobsOf(car.id)]
    ..sort((a, b) {
      final p =
          (paying.contains(b.id) ? 1 : 0) - (paying.contains(a.id) ? 1 : 0);
      return p != 0 ? p : b.tarih.compareTo(a.tarih);
    });
  final got = await showDialog<Object>(
    context: context,
    builder: (d) => _SearchPick<Object>(
      title: 'Which Work done fitted ${i.name}?',
      items: [const AddNew(''), ...jobs],
      text: (x) =>
          x is Job ? [x.title, x.tarih, x.note] : const ['New Work done'],
      tile: (x) => x is Job
          ? ListTile(
              dense: true,
              leading: Icon(
                paying.contains(x.id)
                    ? Icons.star_outline
                    : Icons.handyman_outlined,
                color: paying.contains(x.id) ? PL.yellow : null,
              ),
              title: Text(x.title),
              subtitle: Text(
                [
                  if (paying.contains(x.id)) 'its purchase is here',
                  if (x.tarih.isNotEmpty) fmtD(x.tarih),
                  if (x.parts.isNotEmpty) '${x.parts.length} part(s)',
                ].join(' · '),
              ),
              onTap: () => Navigator.pop(d, x),
            )
          : ListTile(
              key: const ValueKey('job-new'),
              dense: true,
              leading: const Icon(Icons.add),
              title: const Text('New Work done'),
              onTap: () => Navigator.pop(d, x),
            ),
    ),
  );
  if (got == null || !context.mounted) return;
  await openPage(
    context,
    JobEditor(car: car, job: got is Job ? got : null, fit: [i]),
  );
}

/// Adds [i] to the parts a wishlist item of its car needs.
Future<void> addItemToWish(BuildContext context, Store st, Item i) async {
  final car = await _carFor(context, st, i, 'Wishlist of which car?');
  if (car == null || !context.mounted) return;
  final list = [
    for (final w in st.wishOf(car.id))
      if (w.active && !w.needs.any((n) => n.items.contains(i.id))) w,
  ];
  if (list.isEmpty) {
    return snack(context, '${car.title} has no open wishlist item.');
  }
  final w = await showDialog<WishItem>(
    context: context,
    builder: (d) => _SearchPick<WishItem>(
      title: 'Which wishlist item needs ${i.name}?',
      items: list,
      text: (w) => [w.title, w.why, w.note],
      tile: (w) => ListTile(
        dense: true,
        leading: const Icon(Icons.checklist),
        title: Text(w.title),
        subtitle: Text(w.status),
        onTap: () => Navigator.pop(d, w),
      ),
    ),
  );
  if (w == null || !context.mounted) return;
  final used = {for (final n in w.needs) n.k};
  var k = 1;
  while (used.contains('n$k')) {
    k++;
  }
  await st.addWishNeeds(car.id, w, [
    PartNeed({
      'k': 'n$k',
      'name': i.name,
      'partNo': i.partNo,
      'items': [i.id],
    }).toMap(),
  ]);
}
