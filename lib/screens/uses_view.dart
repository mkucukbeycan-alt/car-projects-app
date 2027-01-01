// "Parts and costs" on Work done and on the wishlist (owner 2026-12-24):
// one list, one Add button and one search over the parts and the ledger. A
// part and its purchase are one row; picking it brings its money along.
import 'package:garage_money/garage_money.dart' show currencies, todayStr;
import 'package:material_ui/material_ui.dart';

import '../calc.dart' show jobTotal, notCounted;
import '../allocation.dart';
import '../edit.dart';
import '../format.dart';
import '../inventory.dart';
import '../job_parts.dart' show partCostId;
import '../models.dart';
import '../readiness.dart' show inHandStates;
import '../shelf.dart' show garageCostsAsCosts;
import '../store.dart';
import '../theme.dart';
import '../uses.dart';
import '../widgets.dart';
import 'readiness_view.dart' show claimsOf;

/// Something new, typed in the search's "Add something new".
class NewUse {
  final String name;
  final bool part; // else labour or a service
  final double? amount;
  final String amountF; // as typed, when it is a formula
  final String pb;
  final String date; // the day it was paid
  const NewUse(
    this.name,
    this.part,
    this.amount,
    this.amountF,
    this.pb,
    this.date,
  );
}

/// What was ticked in the search.
class PickedUses {
  final List<List<Item>> parts;
  final List<Cost> costs;
  final List<ShelfItem> shelf;
  final NewUse? fresh;
  const PickedUses(this.parts, this.costs, this.shelf, this.fresh);
}

/// The ledger of [car] plus the garage costs, by id.
Map<String, Cost> costsById(Store st, String car) => {
  for (final c in st.costsOf(car)) c.id: c,
  for (final c in garageCostsAsCosts(st.gcosts)) c.id: c,
};

/// [lines] (stored line maps) in one amount: in their own currency when
/// they share one, else in [car]'s. '–' when they hold no money.
String usesMoney(Store st, Car car, List<Map<String, dynamic>> lines) {
  final costs = costsById(st, car.id);
  final byPb = <String, double>{};
  for (final m in lines) {
    final l = JobLine(m);
    for (final id in l.costIds) {
      final c = costs[id];
      if (c == null) continue;
      byPb[c.pb] = (byPb[c.pb] ?? 0) + shareOf(l, c);
    }
    if (l.costIds.isEmpty && l.tutar != null) {
      byPb[l.pb] = (byPb[l.pb] ?? 0) + l.tutar!;
    }
  }
  byPb.removeWhere((_, v) => cents(v) == 0);
  if (byPb.isEmpty) return '–';
  if (byPb.length == 1) {
    return amt(cents(byPb.values.single), byPb.keys.single);
  }
  final t = jobTotal(
    Job('', {'tarih': todayStr(), 'lines': lines}),
    car,
    costs.values.toList(),
    st.money,
  );
  return cm(t, car.currency);
}

/// Why a part brings no money, in the words of the list; '' when it does.
String whyNoMoney(PiecesMoney m) => switch (m.why) {
  NoMoney.none => '',
  NoMoney.noCost => m.lines.isEmpty ? 'no cost recorded' : '',
  NoMoney.elsewhere =>
    m.paidIn.isEmpty
        ? 'already paid in another Work done'
        : 'paid in ${m.paidIn.map((t) => '“$t”').join(', ')}',
  NoMoney.otherCar => 'paid on another car',
};

/// The heading and the bordered list of rows, with the total last.
class UsesCard extends StatelessWidget {
  final VoidCallback onAdd;
  final List<Widget> rows;
  final String totalLabel;
  final String? total; // null: nothing to add up
  final int left; // amounts not in [total] (jobSum)
  final String empty;
  const UsesCard({
    super.key,
    required this.onAdd,
    required this.rows,
    required this.totalLabel,
    required this.total,
    this.left = 0,
    required this.empty,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SectionTitle(
        'Parts and costs',
        trailing: FilledButton.icon(
          key: const ValueKey('uses-add'),
          icon: const Icon(Icons.add, size: 20),
          label: const Text('Add'),
          onPressed: onAdd,
        ),
      ),
      const SizedBox(height: 4),
      if (rows.isEmpty)
        Text(empty, style: const TextStyle(color: PL.muted))
      else
        Material(
          color: PL.surface2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: PL.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final r in rows) ...[r, const Divider(height: 1)],
              if (total != null)
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              left == 0 ? totalLabel : 'Known total',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (left > 0)
                              Text(
                                notCounted(left),
                                key: const ValueKey('uses-left-out'),
                                style: const TextStyle(
                                  color: PL.orange,
                                  fontSize: 13,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Text(
                        total!,
                        key: const ValueKey('uses-total'),
                        style: PL.display(24),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
    ],
  );
}

/// One row of the list: what it is, how it stands, its money.
class UseTile extends StatelessWidget {
  final String name;
  final List<String> sub;
  final String money;
  final Color? subColor;
  final VoidCallback? onTap;
  const UseTile({
    super.key,
    required this.name,
    required this.sub,
    this.money = '',
    this.subColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 14),
    title: Text(name),
    subtitle: Text(
      sub.where((s) => s.isNotEmpty).join(' · '),
      style: TextStyle(color: subColor ?? PL.muted, fontSize: 13),
    ),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          money,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
        ),
        if (onTap != null) const Icon(Icons.chevron_right, color: PL.muted),
      ],
    ),
    onTap: onTap,
  );
}

/// The sheet that opens from a row. [body] is rebuilt after every change.
Future<void> useSheet(
  BuildContext context, {
  required List<Widget> Function(BuildContext, StateSetter) body,
  required VoidCallback onRemove,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (s) => StatefulBuilder(
    builder: (s, set) => SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          18,
          0,
          18,
          18 + MediaQuery.viewInsetsOf(s).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...body(s, set),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey('use-remove'),
                    onPressed: () {
                      Navigator.pop(s);
                      onRemove();
                    },
                    child: const Text('Take off this job'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('use-ok'),
                    onPressed: () => Navigator.pop(s),
                    child: const Text('OK'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  ),
);

/// Title and one line under it, on top of a row's sheet.
List<Widget> useSheetHead(String name, String sub) => [
  Text(name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w500)),
  if (sub.isNotEmpty)
    Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(sub, style: const TextStyle(color: PL.muted)),
    ),
  const SizedBox(height: 14),
];

/// "How many did this job use?" with minus and plus.
class PiecesStepper extends StatelessWidget {
  final int n;
  final int of; // 0: no limit shown
  final ValueChanged<int> onChanged;
  const PiecesStepper({
    super.key,
    required this.n,
    required this.of,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      children: [
        const Expanded(child: Text('How many for this job?')),
        IconButton.outlined(
          key: const ValueKey('use-less'),
          tooltip: 'One fewer',
          icon: const Icon(Icons.remove),
          onPressed: n > 1 ? () => onChanged(n - 1) : null,
        ),
        SizedBox(
          width: 72,
          child: Text(
            of == 0 ? '$n' : '$n of $of',
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        IconButton.outlined(
          key: const ValueKey('use-more'),
          tooltip: 'One more',
          icon: const Icon(Icons.add),
          onPressed: of == 0 || n < of ? () => onChanged(n + 1) : null,
        ),
      ],
    ),
  );
}

/// What counts here and what stays free, on a dark panel.
class CountedPanel extends StatelessWidget {
  final List<(String, String)> rows;
  const CountedPanel(this.rows, {super.key});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: PL.bg,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      children: [
        for (final (k, r) in rows.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    r.$1,
                    style: TextStyle(color: k == 0 ? PL.text : PL.muted),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  r.$2,
                  style: TextStyle(
                    color: k == 0 ? PL.text : PL.muted,
                    fontWeight: k == 0 ? FontWeight.w700 : null,
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// Saves the purchase of [f] in the ledger of [car] on [date], with its
/// part when it is one, so both exist and belong together. Returns the
/// cost id and the part id ('' for labour), or null when refused.
Future<(String, String)?> saveNewPurchase(
  BuildContext context,
  Store st,
  Car car,
  NewUse f, {
  required CostType type,
  String usedOn = '',
}) async {
  final r = await st.saveCostChecked(car.id, {
    'item': f.name,
    'tutar': f.amount,
    'tutarF': f.amountF,
    'pb': f.pb,
    'tarih': f.date,
    'type': type.key,
    'inv': f.part ? 'parts' : 'none',
  });
  if (!context.mounted || !linkSaved(context, r)) return null;
  if (!f.part) {
    snack(context, '“${f.name}” is saved in Costs too.');
    return (r.id, '');
  }
  final i = await st.saveItemChecked({
    'name': f.name,
    'carId': car.id,
    'state': 'In stock',
    'costCar': car.id,
    'cost': r.id,
    'unitCost': f.amount,
    'pb': f.pb,
    'src': 'purchase',
    // In hand from the day it was paid, or used if that was earlier: a
    // later day would keep it in stock after the work that fitted it.
    'createdAt': usedOn.isNotEmpty && usedOn.compareTo(f.date) < 0
        ? usedOn
        : f.date,
  });
  if (!context.mounted || !linkSaved(context, i)) return null;
  snack(context, '“${f.name}” is saved in Costs and in Parts too.');
  return (r.id, i.id);
}

/// One row of the search.
class _Found {
  final String key;
  final String name;
  final List<String> sub;
  final List<Map<String, dynamic>> lines; // the money it brings
  final String text; // what the search reads
  final int rank; // lower first
  final String date;
  final List<Item> part;
  final Cost? cost;
  final ShelfItem? shelf;

  /// A cost with nothing left: tapping offers to take part of it.
  final bool full;
  const _Found({
    required this.key,
    required this.name,
    required this.sub,
    this.lines = const [],
    required this.text,
    required this.rank,
    this.date = '',
    this.part = const [],
    this.cost,
    this.shelf,
    this.full = false,
  });
}

/// The search over parts and costs. Pops a [PickedUses], or null.
class UsesPicker extends StatefulWidget {
  final Car car;
  final String title; // the job's name: likely rows come first
  final bool wish; // planned work: ordered parts and the shelf too
  final String jobId;
  final Set<String> takenItems;
  final Set<String> takenCosts;

  /// Purchases of the parts already on the job.
  final Set<String> partCosts;

  /// The day a new purchase was paid, unless changed ('' = today).
  final String date;

  /// What other jobs and wishlist items leave free of a cost.
  final double Function(Cost) left;
  final List<String> Function(Cost) usedBy;

  /// Moves part of a cost used in full elsewhere to this job (true when
  /// taken). Null: such a cost cannot be picked.
  final Future<bool> Function(BuildContext, Cost)? take;
  const UsesPicker({
    super.key,
    required this.car,
    required this.title,
    required this.wish,
    this.jobId = '',
    required this.takenItems,
    required this.takenCosts,
    this.partCosts = const {},
    this.date = '',
    required this.left,
    required this.usedBy,
    this.take,
  });
  @override
  State<UsesPicker> createState() => _UsesPickerState();
}

class _UsesPickerState extends State<UsesPicker> {
  final sel = <String>{};
  String q = '';

  List<_Found> _find(Store st) {
    final car = widget.car.id;
    final costs = costsById(st, car);
    double whole(String cid) => (costs[cid]?.tutar ?? 0).toDouble();
    final claims = widget.wish ? const <String, List<String>>{} : claimsOf(st);
    final wishes = {for (final w in st.wishOf(car)) w.id: w.title};
    bool free(Item i) => !widget.takenItems.contains(i.id);
    final List<List<Item>> groups;
    if (widget.wish) {
      groups = groupItems([
        for (final i in st.items)
          if ((inHandStates.contains(i.state) || i.state == 'Ordered') &&
              free(i))
            i,
      ]);
    } else {
      groups = [
        ...groupItems([
          for (final i in st.items)
            if (i.inStock && free(i) && (i.carId.isEmpty || i.carId == car)) i,
        ]),
        // Parts already on the car (owner 2026-12-24): recorded as fitted
        // by this work, left where they are.
        ...groupItems([
          for (final i in st.items)
            if (i.fitted && i.carId == car && free(i)) i,
        ]),
      ];
    }
    final shown = <String>{}; // purchases that a part row stands for
    final out = <_Found>[];
    for (final g in groups) {
      final m = moneyOf(
        g,
        all: st.items,
        car: car,
        whole: whole,
        jobs: st.jobsOf(car),
        jobId: widget.jobId,
        held: {for (final c in widget.takenCosts) c: whole(c)},
      );
      final buys = {
        for (final i in g)
          if (partCostId(i, car) case final id when id.isNotEmpty) id,
      };
      shown.addAll(buys);
      final date = buys
          .map((id) => costs[id]?.tarih ?? '')
          .fold('', (a, b) => a.compareTo(b) > 0 ? a : b);
      final owner = g.first.carId;
      final planned = {
        for (final i in g)
          for (final c in claims[i.id] ?? const <String>[])
            ?wishes[c.split('/')[1]],
      };
      final onCar = g.first.fitted;
      out.add(
        _Found(
          key: 'part-${g.first.id}',
          name: '${groupName(g)}${g.length > 1 ? ' × ${g.length}' : ''}',
          sub: [
            'Part',
            onCar ? 'already fitted' : groupCounts(g),
            if (owner.isNotEmpty && owner != car) st.car(owner)?.title ?? '',
            g.first.partNo,
            if (date.isNotEmpty) 'bought ${fmtD(date)}',
            whyNoMoney(m),
            if (planned.isNotEmpty) 'on the wishlist: ${planned.join(', ')}',
          ],
          lines: m.lines,
          text: [
            for (final i in {g.first, g.last}) ...[
              i.name,
              i.partNo,
              i.brand,
              i.note,
            ],
            for (final id in buys) costs[id]?.item ?? '',
          ].join(' '),
          rank: owner.isNotEmpty && owner != car
              ? 3
              : onCar
              ? 2
              : 0,
          date: date,
          part: g,
        ),
      );
    }
    for (final c in st.costsOf(car)) {
      if (widget.takenCosts.contains(c.id)) continue;
      final amount = whole(c.id);
      // The part's row already brings this purchase.
      if ((shown.contains(c.id) || widget.partCosts.contains(c.id)) &&
          toldByParts(c.id, car, amount, st.items)) {
        continue;
      }
      final left = widget.left(c);
      final full = amount > 0 && left <= 0;
      final by = widget.usedBy(c).map((t) => '“$t”').join(', ');
      out.add(
        _Found(
          key: 'cost-${c.id}',
          name: c.item,
          sub: [
            'Payment',
            fmtD(c.tarih),
            if (full)
              'used in full by ${by.isEmpty ? 'other Work done' : by}'
                  '${widget.take == null ? '' : ' · tap to take part'}'
            else if (cents(left) < cents(amount))
              '${amt(left, c.pb)} still free of ${amt(c.tutar, c.pb)} '
                  '(rest used by $by)',
          ],
          lines: [
            if (!full && amount > 0)
              {
                'costIds': [c.id],
                'shares': {c.id: left},
              },
          ],
          text: [c.item, c.note, c.tarih, c.project].join(' '),
          rank: full ? 4 : 0,
          date: c.tarih,
          cost: c,
          full: full,
        ),
      );
    }
    if (widget.wish) {
      for (final x in st.shelf) {
        if (x.isUsedUp || widget.takenItems.contains(x.id)) continue;
        out.add(
          _Found(
            key: 'shelf-${x.id}',
            name: x.name,
            sub: const ['On the shelf'],
            text: '${x.name} shelf',
            rank: 1,
            shelf: x,
          ),
        );
      }
    }
    final like = {for (final f in out) f.key: likeness(widget.title, f.text)};
    out.sort((a, b) {
      final l = like[b.key]!.compareTo(like[a.key]!);
      if (l != 0) return l;
      if (a.rank != b.rank) return a.rank.compareTo(b.rank);
      final d = b.date.compareTo(a.date);
      return d != 0 ? d : naturalCompare(a.name, b.name);
    });
    return out;
  }

  Future<void> _tap(BuildContext context, _Found f) async {
    if (sel.contains(f.key)) return setState(() => sel.remove(f.key));
    if (f.full) {
      if (widget.take == null) return;
      if (!await widget.take!(context, f.cost!) || !mounted) return;
    }
    setState(() => sel.add(f.key));
  }

  void _done(List<_Found> all, [NewUse? fresh]) {
    final on = [
      for (final f in all)
        if (sel.contains(f.key)) f,
    ];
    Navigator.pop(
      context,
      PickedUses(
        [
          for (final f in on)
            if (f.part.isNotEmpty) f.part,
        ],
        [for (final f in on) ?f.cost],
        [for (final f in on) ?f.shelf],
        fresh,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final all = _find(st);
    final list = [
      for (final f in all)
        if (matchesQuery(q, [f.text])) f,
    ];
    final on = [
      for (final f in all)
        if (sel.contains(f.key)) f,
    ];
    // A payment ticked next to its own part counts once.
    final byCost = {for (final f in on) ?f.cost?.id};
    final money = usesMoney(st, widget.car, [
      for (final f in on)
        for (final l in f.lines)
          if (f.cost != null ||
              !(l['costIds'] as List).any((id) => byCost.contains(id)))
            l,
    ]);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.wish ? 'What does this job need?' : 'What did this job use?',
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: TextField(
              key: const ValueKey('uses-search'),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search parts and costs',
              ),
              onChanged: (v) => setState(() => q = v),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: list.length,
              itemBuilder: (context, k) {
                final f = list[k];
                return ListTile(
                  key: ValueKey('uses-${f.key}'),
                  leading: IgnorePointer(
                    child: ExcludeFocus(
                      child: Checkbox(
                        value: sel.contains(f.key),
                        onChanged: f.full && widget.take == null
                            ? null
                            : (_) {},
                      ),
                    ),
                  ),
                  title: Text(f.name),
                  subtitle: Text(
                    f.sub.where((s) => s.isNotEmpty).join(' · '),
                    style: const TextStyle(color: PL.muted, fontSize: 13),
                  ),
                  trailing: Text(
                    f.shelf != null ? '' : usesMoney(st, widget.car, f.lines),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  onTap: f.full && widget.take == null
                      ? null
                      : () => _tap(context, f),
                );
              },
            ),
          ),
          const Divider(height: 1),
          // Always in sight: the list can be hundreds of rows long.
          ListTile(
            key: const ValueKey('uses-new'),
            leading: const Icon(Icons.add, color: PL.blue),
            title: Text(
              q.trim().isEmpty
                  ? 'Not in the list? Add something new'
                  : 'Add “${q.trim()}” as new',
              style: const TextStyle(color: PL.blue),
            ),
            onTap: () async {
              final n = await askNewUse(
                context,
                name: q.trim(),
                wish: widget.wish,
                date: widget.date.isEmpty ? todayStr() : widget.date,
              );
              if (n != null && mounted) _done(all, n);
            },
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  key: const ValueKey('uses-done'),
                  onPressed: on.isEmpty ? null : () => _done(all),
                  child: Text(
                    on.isEmpty
                        ? 'Tick what the job ${widget.wish ? 'needs' : 'used'}'
                        : 'Add ${on.length}${money == '–' ? '' : ' · $money'}',
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Add something new": its name, a part or labour, and what it cost.
Future<NewUse?> askNewUse(
  BuildContext context, {
  required String name,
  required bool wish,
  required String date,
}) => showModalBottomSheet<NewUse>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _NewUseSheet(name: name, wish: wish, date: date),
);

class _NewUseSheet extends StatefulWidget {
  final String name;
  final bool wish;
  final String date;
  const _NewUseSheet({
    required this.name,
    required this.wish,
    required this.date,
  });
  @override
  State<_NewUseSheet> createState() => _NewUseSheetState();
}

class _NewUseSheetState extends State<_NewUseSheet> {
  late final name = TextEditingController(text: widget.name);
  final amount = TextEditingController();
  bool part = true;
  String pb = 'TL';
  late String date = widget.date;

  @override
  void dispose() {
    name.dispose();
    amount.dispose();
    super.dispose();
  }

  void _add() {
    final a = parseAmt(amount.text);
    if (name.text.trim().isEmpty) return snack(context, 'Give it a name.');
    if (a.err) return snack(context, 'Check the amount.');
    Navigator.pop(
      context,
      NewUse(name.text.trim(), part, a.v, a.f ?? '', pb, date),
    );
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        18,
        0,
        18,
        18 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...useSheetHead('Add something new', ''),
          TextField(
            key: const ValueKey('new-use-name'),
            controller: name,
            autofocus: widget.name.isEmpty,
            decoration: const InputDecoration(labelText: 'What is it?'),
          ),
          const SizedBox(height: 12),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: true, label: Text('A part')),
              ButtonSegment(value: false, label: Text('Labour or service')),
            ],
            selected: {part},
            onSelectionChanged: (v) => setState(() => part = v.first),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('new-use-amount'),
                  controller: amount,
                  keyboardType: decimalKb,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'What you paid',
                    helperText: widget.wish
                        ? 'Leave empty if it is still to buy'
                        : 'Can stay empty',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              DropdownButton<String>(
                value: pb,
                items: [
                  for (final p in currencies)
                    DropdownMenuItem(value: p, child: Text(p)),
                ],
                onChanged: (v) => setState(() => pb = v!),
              ),
            ],
          ),
          // Labour typed on a Work done counts on the day of the work.
          if (amount.text.trim().isNotEmpty && (part || widget.wish)) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const ValueKey('new-use-date'),
                icon: const Icon(Icons.event, size: 18),
                label: Text('Paid on ${fmtD(date)}'),
                onPressed: () async {
                  final d = await pickDate(context, date);
                  if (d != null) setState(() => date = d);
                },
              ),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            key: const ValueKey('new-use-add'),
            onPressed: _add,
            child: const Text('Add to this job'),
          ),
        ],
      ),
    ),
  );
}

/// The ledger costs of a row, in its sheet: tap one to use only part of
/// it; with several, each can be taken off on its own.
class LineCosts extends StatelessWidget {
  final JobLine line;
  final Map<String, Cost> costs;
  final void Function(Cost) onShare;
  final void Function(String costId) onRemove;
  const LineCosts({
    super.key,
    required this.line,
    required this.costs,
    required this.onShare,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final id in line.costIds)
        if (costs[id] case final c?) ...[
          CountedPanel([
            ('Counted in this job', amt(shareOf(line, c), c.pb)),
            ('${c.item}, ${fmtD(c.tarih)}', amt(c.tutar, c.pb)),
          ]),
          Wrap(
            children: [
              TextButton(
                key: ValueKey('use-share-$id'),
                onPressed: () => onShare(c),
                child: const Text('Use only part of it…'),
              ),
              if (line.costIds.length > 1)
                TextButton(
                  onPressed: () => onRemove(id),
                  child: const Text('Take this one off'),
                ),
            ],
          ),
        ] else
          ListTile(
            title: const Text('(cost removed)'),
            trailing: IconButton(
              tooltip: 'Remove',
              icon: const Icon(Icons.close),
              onPressed: () => onRemove(id),
            ),
          ),
    ],
  );
}

/// Which hand-linked lines ([lineCosts]: their cost ids) are the purchase
/// of just one of the part rows ([partCosts]: row key -> its purchases):
/// line index -> row key. Such a line and its part show as one row.
Map<int, String> linesOfParts(
  List<List<String>> lineCosts,
  Map<String, Set<String>> partCosts,
) {
  final out = <int, String>{};
  for (final (k, ids) in lineCosts.indexed) {
    if (ids.isEmpty) continue;
    final rows = [
      for (final e in partCosts.entries)
        if (ids.any(e.value.contains)) e.key,
    ];
    if (rows.length == 1 && ids.every(partCosts[rows.single]!.contains)) {
      out[k] = rows.single;
    }
  }
  return out;
}
