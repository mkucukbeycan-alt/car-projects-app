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
