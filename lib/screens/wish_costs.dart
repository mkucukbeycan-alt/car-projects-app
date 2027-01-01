// Parts and costs of a wishlist item (owner 2026-12-24: one list, one Add
// button, like Work done). Parts in hand, ordered or still to buy, and
// payments made ahead (owner 2026-12-19), whole or a share. When the item
// is recorded as Work done, these move there (Store.wishToWork), so a cost
// is linked once. The ledger stays the only place money counts.
import 'package:garage_money/garage_money.dart' show todayStr;
import 'package:material_ui/material_ui.dart';

import '../allocation.dart';
import '../calc.dart';
import '../edit.dart';
import '../format.dart';
import '../inventory.dart' show groupName;
import '../job_parts.dart' show partCostId;
import '../models.dart';
import '../readiness.dart';
import '../store.dart';
import '../theme.dart';
import '../uses.dart';
import '../widgets.dart';
import 'readiness_view.dart';
import 'uses_view.dart';
import 'wish_done.dart' show usualJobType;

/// What Work done records and other wishlist items take of [c] ([wishId]
/// and [lines], the item on screen, left out).
double takenOutside(Store st, String car, Cost c, {required String wishId}) {
  final whole = (c.tutar ?? 0).toDouble();
  var t = 0.0;
  for (final (_, v) in usesOf(c.id, whole, st.jobsOf(car))) {
    t += v;
  }
  for (final (_, v) in wishUsesOf(
    c.id,
    whole,
    st.wishOf(car),
    exceptWish: wishId,
  )) {
    t += v;
  }
  return t;
}

/// The "Parts and costs" section of the wishlist item editor. [lines] are
/// stored Work done lines (maps), one per linked cost; [needs] are stored
/// [PartNeed] maps.
class WishUses extends StatefulWidget {
  final Car car;
  final String wishId; // '' for an item not saved yet
  final String title;
  final List<Map<String, dynamic>> lines;
  final List<Map<String, dynamic>> needs;
  final ValueChanged<List<Map<String, dynamic>>> onLines;
  final ValueChanged<List<Map<String, dynamic>>> onNeeds;

  /// How a part comes and whether it fits (its own dialog).
  final Future<void> Function(BuildContext, int need) onDetails;
  const WishUses({
    super.key,
    required this.car,
    required this.wishId,
    required this.title,
    required this.lines,
    required this.needs,
    required this.onLines,
    required this.onNeeds,
    required this.onDetails,
  });
  @override
  State<WishUses> createState() => _WishUsesState();
}

class _WishUsesState extends State<WishUses> {
  // Kept here too, so an open sheet reads a change at once.
  late var lines = widget.lines;
  late var needs = widget.needs;

  @override
  void didUpdateWidget(WishUses old) {
    super.didUpdateWidget(old);
    lines = widget.lines;
    needs = widget.needs;
  }

  Car get car => widget.car;
  String get wishId => widget.wishId;

  void _setNeeds(List<Map<String, dynamic>> v) {
    setState(() => needs = v);
    widget.onNeeds(v);
  }

  void _setLines(List<Map<String, dynamic>> v) {
    setState(() => lines = v);
    widget.onLines(v);
  }

  /// The rows' money, from what is on screen: need key -> what its parts
  /// bring. A purchase linked by hand counts once, there.
  Map<String, PiecesMoney> _money(Store st) {
    final costs = costsById(st, car.id);
    double whole(String cid) => (costs[cid]?.tutar ?? 0).toDouble();
    final items = {for (final i in st.items) i.id: i};
    final held = {
      for (final l in lines)
        for (final id in JobLine(l).costIds) id: whole(id),
    };
    return {
      for (final m in needs)
        '${m['k']}': moneyOf(
          [
            for (final id in PartNeed(m).items)
              if (items[id] case final i?)
                if (!i.fitted &&
                    (i.inStock || i.state == 'Ordered') &&
                    (i.carId.isEmpty || i.carId == car.id))
                  i,
          ],
          all: st.items,
          car: car.id,
          whole: whole,
          jobs: st.jobsOf(car.id),
          held: held,
        ),
    };
  }

  Set<String> _buys(Store st, Map<String, dynamic> need) => {
    for (final id in PartNeed(need).items)
      if (st.item(id) case final i?)
        if (partCostId(i, car.id) case final cid when cid.isNotEmpty) cid,
  };

  /// Payment lines that are the purchase of one part row: line -> need.
  Map<int, String> _paidBy(Store st) => linesOfParts(
    [for (final l in lines) JobLine(l).costIds],
    {for (final m in needs) '${m['k']}': _buys(st, m)},
  );

  List<String> _usedBy(Store st, Cost c) {
    final whole = (c.tutar ?? 0).toDouble();
    return [
      for (final (j, _) in usesOf(c.id, whole, st.jobsOf(car.id))) j.title,
      for (final (w, _) in wishUsesOf(
        c.id,
        whole,
        st.wishOf(car.id),
        exceptWish: wishId,
      ))
        'wishlist: ${w.title}',
    ];
  }

  double _left(Store st, Cost c) => leftOf(
    (c.tutar ?? 0).toDouble(),
    takenOutside(st, car.id, c, wishId: wishId),
  );

  Map<String, dynamic> _need(
    List<Map<String, dynamic>> have,
    Map<String, dynamic> m,
  ) {
    final used = {for (final x in have) '${x['k']}'};
    var n = 1;
    while (used.contains('n$n')) {
      n++;
    }
    return PartNeed({'k': 'n$n', ...m}).toMap();
  }

  Future<void> _add(BuildContext context, Store st) async {
    final got = await openPage<PickedUses>(
      context,
      UsesPicker(
        car: car,
        title: widget.title,
        wish: true,
        takenItems: {
          for (final m in needs) ...[
            ...PartNeed(m).items,
            if (PartNeed(m).shelf.isNotEmpty) PartNeed(m).shelf,
          ],
        },
        takenCosts: {for (final l in lines) ...JobLine(l).costIds},
        partCosts: {for (final m in needs) ..._buys(st, m)},
        left: (c) => _left(st, c),
        usedBy: (c) => _usedBy(st, c),
      ),
    );
    if (got == null || !context.mounted) return;
    final parts = [...needs];
    final paid = [...lines];
    for (final g in got.parts) {
      parts.add(
        _need(parts, {
          'name': groupName(g),
          'partNo': g.first.partNo,
          'qty': g.length,
          'items': [for (final i in g) i.id],
        }),
      );
    }
    for (final x in got.shelf) {
      parts.add(_need(parts, {'name': x.name, 'shelf': x.id}));
    }
    for (final c in got.costs) {
      final left = _left(st, c);
      paid.add({
        'item': c.item,
        'pb': c.pb,
        'costIds': [c.id],
        // Partly used elsewhere: take what is left, not the whole.
        if (cents(left) < cents((c.tutar ?? 0).toDouble()))
          'shares': {c.id: left},
      });
    }
    if (got.fresh case final f?) {
      if (f.amount == null) {
        if (f.part) {
          parts.add(_need(parts, {'name': f.name})); // still to buy
        } else {
          paid.add({'item': f.name}); // labour to come
        }
      } else {
        final r = await saveNewPurchase(
          context,
          st,
          car,
          f,
          type: usualJobType(st, car.id),
        );
        if (r != null) {
          if (f.part) {
            parts.add(
              _need(parts, {
                'name': f.name,
                'items': [r.$2],
              }),
            );
          } else {
            paid.add({
              'item': f.name,
              'pb': f.pb,
              'costIds': [r.$1],
            });
          }
        }
      }
    }
    if (!mounted) return;
    _setNeeds(parts);
    _setLines(paid);
  }

  Future<void> _share(BuildContext context, Store st, int k, Cost c) async {
    final l = JobLine(lines[k]);
    final whole = (c.tutar ?? 0).toDouble();
    final mine = l.shares[c.id] ?? whole;
    final left = leftOf(whole, takenOutside(st, car.id, c, wishId: wishId));
    final ctl = TextEditingController(text: amountText(mine, ''));
    final v = await showDialog<double>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Share of ${c.item}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${amt(c.tutar, c.pb)} on ${fmtD(c.tarih)}. Free for this '
              'item: ${amt(left, c.pb)}. The rest stays free for other '
              'work.',
              style: const TextStyle(color: PL.muted),
            ),
            TextField(
              key: const ValueKey('wish-share-amount'),
              controller: ctl,
              autofocus: true,
              keyboardType: decimalKb,
              decoration: InputDecoration(labelText: 'Amount (${c.pb})'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(d, whole),
            child: const Text('Whole cost'),
          ),
          FilledButton(
            key: const ValueKey('wish-share-ok'),
            onPressed: () => Navigator.pop(d, parseAmt(ctl.text).v),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    // Not disposed here: the dialog still draws the field while it closes.
    if (v == null || !context.mounted) return;
    if (v <= 0 || !fits(left, 0, v)) {
      return snack(
        context,
        'Choose an amount above 0 and up to ${amt(left, c.pb)}.',
      );
    }
    final m = {...lines[k]};
    final shares = {...l.shares};
    if (cents(v) == cents(whole)) {
      shares.remove(c.id);
    } else {
      shares[c.id] = cents(v);
    }
    if (shares.isEmpty) {
      m.remove('shares');
    } else {
      m['shares'] = shares;
    }
    _setLines([...lines]..[k] = m);
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final costs = costsById(st, car.id);
    final money = _money(st);
    final paidBy = _paidBy(st);
    final (total, left) = jobSum(
      Job('', {
        'tarih': todayStr(),
        'lines': [...lines, for (final m in money.values) ...m.lines],
      }),
      car,
      costs.values.toList(),
      st.money,
    );
    final items = itemsById(st);
    final claims = claimsOf(st);
    final shelf = shelfById(st);
    return UsesCard(
      onAdd: () => _add(context, st),
      empty:
          'Nothing here yet. Tap Add for what this job needs: a part you '
          'have or must buy, or something you already paid for.',
      totalLabel: 'Paid so far',
      total: cm(total, car.currency),
      left: left,
      rows: [
        for (final (k, m) in needs.indexed)
          _needTile(context, st, k, PartNeed(m), items, claims, shelf, [
            for (final e in paidBy.entries)
              if (e.value == '${m['k']}') lines[e.key],
          ], money['${m['k']}']!),
        for (final k in Iterable<int>.generate(lines.length))
          if (!paidBy.containsKey(k)) _lineTile(context, st, k, costs),
      ],
    );
  }

  Widget _needTile(
    BuildContext context,
    Store st,
    int k,
    PartNeed n,
    Map<String, Item> items,
    Map<String, List<String>> claims,
    Map<String, ShelfItem> shelf,
    List<Map<String, dynamic>> paid,
    PiecesMoney money,
  ) {
    final s = needState(n, items, claims, shelf: shelf);
    final buy = n.items.isEmpty && n.shelf.isEmpty && !s.met;
    final status = s.met
        ? (n.items.isNotEmpty
              ? 'In hand'
              : n.shelf.isNotEmpty
              ? 'On the shelf'
              : 'Workshop supplies it')
        : buy && s.why == 'not in hand'
        ? 'Still to buy'
        : s.why[0].toUpperCase() + s.why.substring(1);
    final others = _purchaseInLines(st, n);
    return UseTile(
      key: ValueKey('wish-need-${n.k}'),
      name: n.name,
      sub: [
        status,
        if ((n.items.isEmpty ? n.qty : n.items.length) case final c when c > 1)
          '$c pieces',
        if (n.route.isNotEmpty && n.route != 'workshop')
          needRoutes[n.route] ?? '',
        if (n.fit.isNotEmpty && n.fit != 'no') fitLabels[n.fit] ?? '',
        if (n.items.isNotEmpty && paid.isEmpty && money.lines.isEmpty)
          others.isEmpty
              ? whyNoMoney(money)
              : 'paid in “$others”, counted once',
      ],
      subColor: s.met ? null : PL.orange,
      money: n.shelf.isNotEmpty
          ? ''
          : usesMoney(st, car, paid.isEmpty ? money.lines : paid),
      onTap: () => _needSheet(context, st, n.k),
    );
  }

  /// The payment line of this item that holds the purchase of [n], by name.
  String _purchaseInLines(Store st, PartNeed n) {
    final buys = _buys(st, n.toMap());
    for (final l in lines) {
      if (JobLine(l).costIds.any(buys.contains)) return JobLine(l).item;
    }
    return '';
  }

  Widget _lineTile(
    BuildContext context,
    Store st,
    int k,
    Map<String, Cost> costs,
  ) {
    final l = JobLine(lines[k]);
    final c = l.costIds.length == 1 ? costs[l.costIds.single] : null;
    return UseTile(
      key: ValueKey('wish-line-$k'),
      name: l.item.isNotEmpty ? l.item : c?.item ?? 'Linked costs',
      sub: [
        if (l.costIds.isEmpty)
          'Not paid yet'
        else ...[
          'Paid',
          if (l.costIds.length > 1)
            '${l.costIds.length} payments'
          else if (c == null)
            '(cost removed)'
          else ...[
            fmtD(c.tarih),
            if (l.shares[c.id] != null) 'part of ${amt(c.tutar, c.pb)}',
          ],
        ],
      ],
      subColor: l.costIds.isEmpty ? PL.orange : null,
      money: usesMoney(st, car, [lines[k]]),
      onTap: () => _lineSheet(context, st, k),
    );
  }

  Future<void> _lineSheet(BuildContext context, Store st, int k) {
    final id = lines[k];
    return useSheet(
      context,
      onRemove: () => _setLines([...lines]..removeAt(k)),
      body: (s, set) {
        final l = JobLine(lines[k]);
        final costs = costsById(st, car.id);
        return [
          ...useSheetHead(
            l.item.isNotEmpty ? l.item : 'Linked costs',
            l.costIds.isEmpty ? 'Work to come, nothing paid yet' : '',
          ),
          if (l.costIds.isNotEmpty)
            LineCosts(
              key: ObjectKey(id),
              line: l,
              costs: costs,
              onShare: (c) async {
                await _share(s, st, k, c);
                if (s.mounted) set(() {});
              },
              onRemove: (cid) {
                final m = {...lines[k]};
                m['costIds'] = [...l.costIds]..remove(cid);
                m['shares'] = {...l.shares}..remove(cid);
                _setLines([...lines]..[k] = m);
                set(() {});
              },
            ),
        ];
      },
    );
  }

  Future<void> _needSheet(BuildContext context, Store st, String key) {
    int at() => needs.indexWhere((m) => '${m['k']}' == key);
    List<Map<String, dynamic>> without() {
      final gone = {
        for (final e in _paidBy(st).entries)
          if (e.value == key) e.key,
      };
      return [
        for (final (k, m) in lines.indexed)
          if (!gone.contains(k)) m,
      ];
    }

    return useSheet(
      context,
      onRemove: () {
        final paid = without();
        _setNeeds([...needs]..removeAt(at()));
        _setLines(paid);
      },
      body: (s, set) {
        final n = PartNeed(needs[at()]);
        final mine = [for (final id in n.items) ?st.item(id)];
        final taken = {for (final m in needs) ...PartNeed(m).items};
        // Spare pieces of the same part, those no other job claims first.
        final claims = claimsOf(st);
        final more = mine.isEmpty
            ? const <Item>[]
            : (sameParts(
                mine.first,
                st.items,
                car: car.id,
                states: const {...inHandStates, 'Ordered'},
                taken: taken,
              )..sort(
                (a, b) => (claims[a.id]?.length ?? 0).compareTo(
                  claims[b.id]?.length ?? 0,
                ),
              ));
        final costs = costsById(st, car.id);
        final money = _money(st)[key]!;
        final paid = [
          for (final e in _paidBy(st).entries)
            if (e.value == key) lines[e.key],
        ];
        final buys = _buys(st, needs[at()]);
        final buy = buys.length == 1 ? costs[buys.single] : null;
        final here = paid.isEmpty ? money.lines : paid;
        final why = here.isEmpty ? whyNoMoney(money) : '';
        void setN(int v) {
          final m = {...needs[at()]};
          if (mine.isNotEmpty) {
            final ids = [...n.items];
            m['items'] = v < ids.length
                ? ids.sublist(0, v)
                : [...ids, for (final i in more.take(v - ids.length)) i.id];
            // Each piece brings its own share from here on.
            _setLines(without());
          }
          m['qty'] = v;
          _setNeeds([...needs]..[at()] = PartNeed(m).toMap());
          set(() {});
        }

        return [
          ...useSheetHead(
            n.name,
            buy != null
                ? 'Bought ${fmtD(buy.tarih)} for ${amt(buy.tutar, buy.pb)}'
                : n.shelf.isNotEmpty
                ? 'On the shelf'
                : n.items.isEmpty
                ? 'No part linked yet'
                : 'No purchase recorded for this car',
          ),
          if (n.shelf.isEmpty &&
              (mine.isEmpty || mine.length + more.length > 1))
            PiecesStepper(
              n: mine.isEmpty ? n.qty : mine.length,
              of: mine.isEmpty ? 0 : mine.length + more.length,
              onChanged: setN,
            ),
          if (mine.isNotEmpty)
            CountedPanel([
              ('Counted in this job', usesMoney(st, car, here)),
              if (why.isNotEmpty) (why[0].toUpperCase() + why.substring(1), ''),
              if (buy != null && why.isEmpty && !buy.id.startsWith('@'))
                (
                  'Left for other jobs',
                  amt(
                    leftOf(
                      (buy.tutar ?? 0).toDouble(),
                      takenOutside(st, car.id, buy, wishId: wishId) +
                          jobShare(
                            {'lines': here},
                            buy.id,
                            (buy.tutar ?? 0).toDouble(),
                          ),
                    ),
                    buy.pb,
                  ),
                ),
            ]),
          if (n.shelf.isEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const ValueKey('use-details'),
                onPressed: () async {
                  await widget.onDetails(context, at());
                  if (s.mounted) set(() {});
                },
                child: const Text('How it comes, does it fit…'),
              ),
            ),
        ];
      },
    );
  }
}
