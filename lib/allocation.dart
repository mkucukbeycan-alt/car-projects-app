// Expenses in Work done (Stage 2, R3): a Work done line may point at
// ledger costs (`costIds`) and, optionally, take only part of a cost
// (`shares`: cost id -> amount, in the cost's own currency). The ledger
// stays the only place money is counted; a job's total is derived from
// the shares at each cost's own date. Shares of one cost across all Work
// done records may not exceed the cost (tolerance one cent, on the TOTAL,
// so it cannot accumulate). Board doc 33/34.
import 'models.dart';

/// One cent: rounding never blocks a valid allocation.
const allocTolerance = 0.01;

double cents(double v) => (v * 100).roundToDouble() / 100;

/// What [line] takes of cost [c]: its share, or the whole cost.
double shareOf(JobLine line, Cost c) =>
    line.shares[c.id] ?? (c.tutar ?? 0).toDouble();

/// What job data [jobData] (as stored) takes of cost [costId], given the
/// cost's amount [whole]; 0 when it does not use the cost.
double jobShare(Map<String, dynamic>? jobData, String costId, double whole) {
  if (jobData == null) return 0;
  var t = 0.0;
  for (final l in (jobData['lines'] as List?) ?? const []) {
    if (l is! Map) continue;
    final ids = [for (final x in (l['costIds'] as List?) ?? const []) '$x'];
    if (!ids.contains(costId)) continue;
    final s = l['shares'];
    final v = s is Map ? s[costId] : null;
    t += v is num ? v.toDouble() : whole;
  }
  return t;
}

/// The cost ids a job's data links, with their shares (cost amount from
/// [amountOf] when the line takes the whole cost).
Map<String, double> jobShares(
  Map<String, dynamic>? jobData,
  double Function(String costId) amountOf,
) {
  final out = <String, double>{};
  for (final l in (jobData?['lines'] as List?) ?? const []) {
    if (l is! Map) continue;
    for (final x in (l['costIds'] as List?) ?? const []) {
      final id = '$x';
      out[id] = jobShare(jobData, id, amountOf(id));
    }
  }
  return out;
}

/// Whether [mine] fits in cost [whole] next to what [others] already take.
bool fits(double whole, double others, double mine) =>
    cents(others) + cents(mine) <= whole + allocTolerance;

/// What is left of a cost of [whole] after [taken].
double leftOf(double whole, double taken) {
  final l = cents(whole - taken);
  return l < 0 ? 0 : l;
}

/// Every Work done record (of [jobs]) that uses cost [costId], except
/// [exceptJob], with what it takes.
List<(Job, double)> usesOf(
  String costId,
  double whole,
  Iterable<Job> jobs, {
  String exceptJob = '',
}) => [
  for (final j in jobs)
    if (j.id != exceptJob)
      if (jobShare(j.data, costId, whole) case final s when s > 0) (j, s),
];

/// Wishlist items whose cost lines take part of [costId] (owner
/// 2026-12-19: costs paid ahead for planned work), [exceptWish] left out.
/// They hold the cost until the item becomes Work done.
List<(WishItem, double)> wishUsesOf(
  String costId,
  double whole,
  Iterable<WishItem> wishes, {
  String exceptWish = '',
}) => [
  for (final w in wishes)
    if (w.id != exceptWish)
      if (jobShare(w.data, costId, whole) case final s when s > 0) (w, s),
];

/// Costs of [jobs] whose shares add up to more than the cost (a cost
/// edited or re-imported lower after it was shared out): cost id ->
/// total taken.
Map<String, double> overAllocated(Iterable<Job> jobs, Iterable<Cost> costs) {
  final out = <String, double>{};
  for (final c in costs) {
    final whole = (c.tutar ?? 0).toDouble();
    var t = 0.0;
    for (final j in jobs) {
      t += jobShare(j.data, c.id, whole);
    }
    if (t > 0 && !fits(whole, 0, t)) out[c.id] = t;
  }
  return out;
}

/// Job data [jobData] with its share of cost [costId] (amount [whole])
/// brought down to [newTotal]: later lines give up their part first; at 0
/// the cost is unlinked from every line. Used when part of a cost is moved
/// to another Work done record (the ledger cost itself never changes).
Map<String, dynamic> withShare(
  Map<String, dynamic> jobData,
  String costId,
  double whole,
  double newTotal,
) {
  final lines = [
    for (final l in (jobData['lines'] as List?) ?? const [])
      if (l is Map) Map<String, dynamic>.from(l) else l,
  ];
  var over = cents(jobShare(jobData, costId, whole) - newTotal);
  for (var i = lines.length - 1; i >= 0 && over > 0; i--) {
    final l = lines[i];
    if (l is! Map<String, dynamic>) continue;
    final ids = [for (final x in (l['costIds'] as List?) ?? const []) '$x'];
    if (!ids.contains(costId)) continue;
    final shares = <String, dynamic>{
      ...?(l['shares'] as Map?)?.cast<String, dynamic>(),
    };
    final v = shares[costId];
    final has = v is num ? v.toDouble() : whole;
    final keep = cents(has - over);
    if (keep <= allocTolerance) {
      over = cents(over - has);
      l['costIds'] = [
        for (final x in ids)
          if (x != costId) x,
      ];
      shares.remove(costId);
    } else {
      over = 0;
      shares[costId] = keep;
    }
    if (shares.isEmpty) {
      l.remove('shares');
    } else {
      l['shares'] = shares;
    }
  }
  return {...jobData, 'lines': lines};
}

/// The name a Work done line is saved under. A line left without a name
/// but linked to ledger costs takes the costs' name (one name when they
/// share it, else the first plus how many more), so its links are never
/// dropped on save. Null: the line has no name to take.
String? lineNameFor(String typed, List<String> linkedCostNames) {
  final t = typed.trim();
  if (t.isNotEmpty) return t;
  final names = <String>[
    for (final n in linkedCostNames)
      if (n.trim().isNotEmpty) n.trim(),
  ];
  if (names.isEmpty) return null;
  final distinct = names.toSet().toList();
  if (distinct.length == 1) return distinct.first;
  return '${distinct.first} + ${distinct.length - 1} more';
}
