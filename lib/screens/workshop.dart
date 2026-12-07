// The Garage tab: the workshop itself, not the cars. Its shelf (tools,
// cleaners, paints…), spare parts not on a car, and what the place costs.
import 'package:garage_money/garage_money.dart';
import 'package:material_ui/material_ui.dart';

import '../edit.dart';
import '../format.dart';
import '../models.dart';
import '../plan.dart';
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
            Tab(text: 'Spare parts (${st.parts.length})'),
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
          1 => const PartEditor(),
          _ => const GarageCostEditor(),
        }),
      ),
      body: TabBarView(
        controller: tabs,
        children: const [_ShelfTab(), _PartsTab(), _CostsTab()],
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

class _ShelfTab extends StatefulWidget {
  const _ShelfTab();
  @override
  State<_ShelfTab> createState() => _ShelfTabState();
}

class _ShelfTabState extends State<_ShelfTab> {
  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final kinds = {for (final x in st.shelf) x.kind}.toList()..sort();
    return Searchable(
      hint: 'Search tools and supplies',
      chips: kinds.length > 1 ? kinds : const [],
      builder: (q, kind) {
        final list = [
          for (final x in st.shelf)
            if ((kind.isEmpty || x.kind == kind) &&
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
                  ].join(' · '),
                ),
                onTap: () => openPage(context, ShelfEditor(item: x)),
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
  const ShelfEditor({super.key, this.item});
  @override
  State<ShelfEditor> createState() => _ShelfEditorState();
}

class _ShelfEditorState extends State<ShelfEditor> {
  late final x = widget.item;
  late final name = TextEditingController(text: x?.name);
  late final brand = TextEditingController(text: x?.brand);
  late final qty = TextEditingController(text: x?.qty);
  late final place = TextEditingController(text: x?.place);
  late final usedOn = TextEditingController(text: x?.usedOn);
  late final note = TextEditingController(text: x?.note);
  late String kind = x?.kind ?? 'Tool';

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
        title: Text(x == null ? 'Add to shelf' : 'Shelf item'),
        actions: [
          if (x != null)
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
            onPressed: () {
              if (name.text.trim().isEmpty) return snack(context, 'Name it.');
              st.saveDoc(st.shelfRef, {
                'name': name.text,
                'brand': brand.text,
                'kind': kind,
                'qty': qty.text,
                'place': place.text,
                'usedOn': usedOn.text,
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
          ChoiceRow(shelfKinds, kind, (v) => setState(() => kind = v)),
          tf(
            name,
            'Name',
            autofocus: x == null,
            help: 'e.g. Leather Dye Black',
          ),
          tf(brand, 'Brand', help: 'e.g. Colourlock'),
          tf(qty, 'How much is left', help: 'e.g. 1 can, 0,5 L, half'),
          tf(place, 'Where it is kept'),
          tf(usedOn, 'Used on', help: 'e.g. 997.1 dash, Mustang console'),
          tf(note, 'Note', lines: 4),
        ],
      ),
    );
  }
}

// ---------------- spare parts ----------------

class _PartsTab extends StatelessWidget {
  const _PartsTab();
  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    return Searchable(
      hint: 'Search spare parts: name, part number, place',
      chips: [...partStatuses, for (final c in st.cars) c.title],
      builder: (q, chip) {
        final byStatus = <String, List<SparePart>>{};
        for (final p in st.parts) {
          final carName = st.car(p.carId)?.title ?? 'Garage';
          if (chip.isNotEmpty && chip != p.status && chip != carName) continue;
          if (!matchesQuery(q, [p.name, p.partNo, p.place, p.note, carName])) {
            continue;
          }
          byStatus.putIfAbsent(p.status, () => []).add(p);
        }
        return ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            for (final s in partStatuses)
              if (byStatus[s] != null) ...[
                SectionTitle(s),
                for (final p in byStatus[s]!)
                  ListTile(
                    title: Text(p.name),
                    subtitle: Text(
                      [
                        if (p.partNo.isNotEmpty) p.partNo,
                        st.car(p.carId)?.title ?? 'Garage',
                        if (p.place.isNotEmpty) p.place,
                      ].join(' · '),
                    ),
                    onTap: () => openPage(context, PartEditor(part: p)),
                  ),
              ],
            if (st.parts.isEmpty)
              const Empty(
                'Parts bought but not on a car: in stock, set aside for a car or '
                'project, or for sale.',
              )
            else if (byStatus.isEmpty)
              const Empty('Nothing matches.'),
          ],
        );
      },
    );
  }
}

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
    final t = garageTotals(st.gcosts, m);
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
  const GarageCostEditor({super.key, this.cost});
  @override
  State<GarageCostEditor> createState() => _GarageCostEditorState();
}

class _GarageCostEditorState extends State<GarageCostEditor> {
  late final c = widget.cost;
  late final item = TextEditingController(text: c?.item);
  late final amount = TextEditingController(
    text: c == null ? '' : amountText(c!.tutar, c!.tutarF),
  );
  late final note = TextEditingController(text: c?.note);
  late String kind = c?.kind ?? 'Rent';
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
        title: Text(c == null ? 'Add garage cost' : 'Garage cost'),
        actions: [
          if (c != null)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirm(context, 'Delete this cost?', c!.item)) {
                  return;
                }
                if (!context.mounted) return;
                st.deleteDoc(st.gcostsRef, c!.id);
                Navigator.pop(context);
              },
            ),
          TextButton(
            onPressed: () {
              final a = parseAmt(amount.text);
              if (a.err || a.v == null) {
                return snack(context, 'Enter the amount.');
              }
              st.saveDoc(st.gcostsRef, {
                'item': item.text,
                'kind': kind,
                'tutar': a.v,
                'tutarF': a.f,
                'pb': pb,
                'tarih': date,
                if (monthly) 'monthly': true,
                'until': monthly ? until : '',
                'note': note.text,
              }, id: c?.id);
              Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ChoiceRow(garageCostKinds, kind, (v) => setState(() => kind = v)),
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
        ],
      ),
    );
  }
}
