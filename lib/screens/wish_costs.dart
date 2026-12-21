// Costs of a wishlist item (owner 2026-12-19: "adding costs to the works
// under wishlist"). Parts and work paid for ahead of the job are linked
// here from the ledger, whole or a share, like a Work done line. When the
// item is recorded as Work done, these lines move there (Store.wishToWork),
// so a cost is linked once. The ledger stays the only place money counts.
import 'package:garage_money/garage_money.dart' show todayStr;
import 'package:material_ui/material_ui.dart';

import '../allocation.dart';
import '../calc.dart';
import '../edit.dart';
import '../format.dart';
import '../job_parts.dart' show partCostId, partShareLines, partsInHand;
import '../shelf.dart' show garageCostsAsCosts;
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'jobs.dart' show CostPicker;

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

/// The Costs section of the wishlist item editor. [lines] are stored
/// Work done lines (maps); one line per linked cost.
class WishCosts extends StatelessWidget {
  final Car car;
  final String wishId; // '' for an item not saved yet
  final List<Map<String, dynamic>> lines;
  final ValueChanged<List<Map<String, dynamic>>> onChanged;

  /// Ids of the parts linked to the item (its Parts section). Those in
  /// hand show what they hold of their purchases (owner 2026-12-21:
  /// "wishlist items need to carry costs"), read only.
  final List<String> parts;
  const WishCosts({
    super.key,
    required this.car,
    required this.wishId,
    required this.lines,
    required this.onChanged,
    this.parts = const [],
  });

  List<Cost> _costs(Store st) => st.costsOf(car.id);

  Future<void> _link(BuildContext context, Store st) async {
    final all = [..._costs(st)]..sort((a, b) => b.tarih.compareTo(a.tarih));
    final now = [for (final l in lines) ...JobLine(l).costIds];
    final picked = await openPage<List<String>>(
      context,
      CostPicker(
        costs: all,
        chosen: now,
        left: (c) => leftOf(
          (c.tutar ?? 0).toDouble(),
          takenOutside(st, car.id, c, wishId: wishId),
        ),
        usedBy: (c) => [
          for (final (j, _) in usesOf(
            c.id,
            (c.tutar ?? 0).toDouble(),
            st.jobsOf(car.id),
          ))
            j.title,
          for (final (w, _) in wishUsesOf(
            c.id,
            (c.tutar ?? 0).toDouble(),
            st.wishOf(car.id),
            exceptWish: wishId,
          ))
            'wishlist: ${w.title}',
        ],
      ),
    );
    if (picked == null) return;
    final byId = {for (final c in all) c.id: c};
    final kept = [
      for (final l in lines)
        if (JobLine(l).costIds.any(picked.contains)) l,
    ];
    final had = {for (final l in kept) ...JobLine(l).costIds};
    for (final id in picked) {
      if (had.contains(id)) continue;
      final c = byId[id];
      if (c == null) continue;
      final whole = (c.tutar ?? 0).toDouble();
      final others = takenOutside(st, car.id, c, wishId: wishId);
      kept.add({
        'item': c.item,
        'pb': c.pb,
        'costIds': [id],
        // Partly used elsewhere: take what is left, not the whole.
        if (others > 0) 'shares': {id: leftOf(whole, others)},
      });
    }
    onChanged(kept);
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
    onChanged([...lines]..[k] = m);
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final byId = {for (final c in _costs(st)) c.id: c};
    final all = [..._costs(st), ...garageCostsAsCosts(st.gcosts)];
    final allById = {for (final c in all) c.id: c};
    final items = {for (final i in st.items) i.id: i};
    final inHand = partsInHand(parts, items, car.id);
    // A part whose purchase is linked above is counted once, there.
    double whole(String cid) => (allById[cid]?.tutar ?? 0).toDouble();
    final jobs = st.jobsOf(car.id);
    final money = partShareLines(
      inHand,
      items,
      car.id,
      whole,
      linked: {for (final l in lines) ...JobLine(l).costIds},
      // What Work done records already take of each purchase.
      taken: (cid) =>
          usesOf(cid, whole(cid), jobs).fold(0.0, (a, u) => a + u.$2),
    );
    final partLines = money.lines;
    // Work done records that already pay for a linked part, by title.
    final paidBy = <String, List<String>>{};
    for (final i in money.paidElsewhere) {
      final cid = partCostId(i, car.id);
      for (final (j, _) in usesOf(cid, whole(cid), jobs)) {
        (paidBy[j.title.trim().isEmpty ? 'a Work done' : j.title.trim()] ??= [])
            .add(i.name);
      }
    }
    double sum(List<Map<String, dynamic>> ls) => jobTotal(
      Job('', {'tarih': todayStr(), 'lines': ls}),
      car,
      all,
      st.money,
    );
    final total = sum([...lines, ...partLines]);
    final inParts = sum(partLines);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Costs',
          trailing: TextButton.icon(
            key: const ValueKey('wish-costs-link'),
            icon: const Icon(Icons.add_link, size: 20),
            label: const Text('Link expenses'),
            onPressed: () => _link(context, st),
          ),
        ),
        if (lines.isEmpty && partLines.isEmpty && paidBy.isEmpty)
          const Text(
            'Nothing paid yet. Link expenses already in the ledger, such as '
            'parts bought ahead; they move to Work done when you record it '
            'as done.',
            style: TextStyle(color: PL.muted, fontSize: 12),
          )
        else ...[
          if (lines.isNotEmpty)
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final (k, m) in lines.indexed)
                  for (final id in JobLine(m).costIds)
                    InputChip(
                      key: ValueKey('wish-cost-$id'),
                      avatar: const Icon(Icons.receipt_long, size: 16),
                      label: Text(switch (byId[id]) {
                        null => '(cost removed)',
                        final c => [
                          c.item,
                          fmtD(c.tarih),
                          JobLine(m).shares[id] == null
                              ? amt(c.tutar, c.pb)
                              : '${amt(JobLine(m).shares[id], c.pb)} of '
                                    '${amt(c.tutar, c.pb)}',
                        ].join(' · '),
                      }),
                      onPressed: byId[id] == null
                          ? null
                          : () => _share(context, st, k, byId[id]!),
                      onDeleted: () => onChanged([...lines]..removeAt(k)),
                    ),
              ],
            ),
          for (final e in paidBy.entries)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Already paid in the Work done “${e.key}”, so not counted '
                'here: ${e.value.toSet().join(', ')}. If that work fitted '
                'them, open the part and record it there.',
                key: const ValueKey('wish-costs-paid-elsewhere'),
                style: const TextStyle(color: PL.orange, fontSize: 12),
              ),
            ),
          if (partLines.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'In its linked parts: ${cm(inParts, car.currency)} '
                '(${[for (final l in partLines) '${l['item']}'.replaceFirst('Part: ', '')].join(', ')}). '
                'Fitted by this work when you record it as done.',
                key: const ValueKey('wish-costs-parts'),
                style: const TextStyle(color: PL.muted, fontSize: 12),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Paid so far: ${cm(total, car.currency)}',
              key: const ValueKey('wish-costs-total'),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ],
    );
  }
}
