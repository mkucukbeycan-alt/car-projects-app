// Amounts typed straight into Work done (owner 2026-12-22: "it doesn't
// link the costs that I entered in work done to the car costs"). A line
// with an amount and no linked cost is money too: the car's totals add it
// at the job's date, as a ledger-like cost that is never saved. The Work
// done stays the only place it is kept, so a change there shows at once.
//
// Counted once. Left out are:
// - lines that link a cost, or carry a fitted part's share (their cost is
//   in the ledger already);
// - lines that came from the Excel: its Yapılanlar sheet repeats money the
//   costs sheet already holds;
// - lines whose amount (or whose job's typed total: one bill) is also a
//   cost of the ledger within [sameDays], not used by any Work done.
import 'package:garage_money/garage_money.dart' show daysBetween, isDay;

import 'allocation.dart';
import 'models.dart';

const typedPrefix = 'job:';
bool isTypedCostId(String id) => id.startsWith(typedPrefix);

/// The Work done record a typed cost [id] (`job:<job id>:<line>`) is in.
String jobOfTypedCost(String id) => id.split(':')[1];

/// How far apart a typed line and an equal ledger cost may be dated and
/// still be taken for the same payment.
const sameDays = 7;

class TypedCosts {
  /// Typed amounts to add to the car's totals, as ledger-like costs.
  final counted = <Cost>[];

  /// Typed amounts not added, with the ledger cost that already has them.
  final same = <(Cost, Cost)>[];
}

/// The priced lines [j] brought from the Excel, its own or those of an
/// Excel job merged into it; null when all its lines are Excel's.
List<JobLine>? _excelLines(Job j) {
  final out = <JobLine>[];
  for (final d in [
    j.data,
    for (final m in (j.data['mergedFrom'] as List?) ?? const [])
      if (m is Map) m,
  ]) {
    if (d['src'] != 'xlsx') continue;
    final xl = d['xl'];
    final own = xl is Map ? xl['lines'] : null;
    // A merged job's stored lines are what it brought; for the job itself
    // only its Excel copy tells which lines are Excel's.
    final lines = own ?? (identical(d, j.data) ? null : d['lines']);
    if (lines is! List) {
      if (identical(d, j.data)) return null;
      continue;
    }
    for (final l in lines) {
      if (l is Map) out.add(JobLine(Map<String, dynamic>.from(l)));
    }
  }
  return out;
}

bool _sameAmount(double a, String pa, double b, String pb) =>
    pa == pb && (a - b).abs() <= allocTolerance;

/// The amounts typed into [jobs] of a car whose ledger is [ledger].
TypedCosts typedCostsOf(Iterable<Job> jobs, Iterable<Cost> ledger) {
  final out = TypedCosts();
  final linked = {
    for (final j in jobs)
      for (final l in j.lines) ...l.costIds,
  };
  final free = [
    for (final c in ledger)
      if (c.tutar != null && isDay(c.tarih) && !linked.contains(c.id)) c,
  ];
  Cost? take(double v, String pb, String day) {
    Cost? best;
    var gap = sameDays + 1;
    for (final c in free) {
      if (!_sameAmount(c.tutar!, c.pb, v, pb)) continue;
      // daysBetween is never negative: 0 the wrong way round.
      final g = daysBetween(day, c.tarih) + daysBetween(c.tarih, day);
      if (g < gap) {
        gap = g;
        best = c;
      }
    }
    if (best != null) free.remove(best);
    return best;
  }

  for (final j in jobs) {
    if (!isDay(j.tarih)) continue;
    final excel = _excelLines(j);
    if (excel == null) continue;
    final typed = <Cost>[
      for (final (i, l) in j.lines.indexed)
        if (l.costIds.isEmpty &&
            l.part.isEmpty &&
            (l.tutar ?? 0) != 0 &&
            // Renamed or repriced in the app, it is still Excel's line.
            !excel.any(
              (x) =>
                  x.item == l.item ||
                  _sameAmount(x.tutar ?? 0, x.pb, l.tutar!, l.pb),
            ))
          Cost('$typedPrefix${j.id}:$i', {
            'item': l.item,
            'tutar': l.tutar,
            'pb': l.pb,
            'tarih': j.tarih,
            'type': j.type.key,
            'inv': 'none',
          }),
    ];
    if (typed.length > 1 && typed.every((c) => c.pb == typed.first.pb)) {
      final sum = typed.fold(0.0, (a, c) => a + c.tutar!);
      if (take(sum, typed.first.pb, j.tarih) case final bill?) {
        out.same.addAll([for (final c in typed) (c, bill)]);
        continue;
      }
    }
    for (final c in typed) {
      if (take(c.tutar!, c.pb, c.tarih) case final x?) {
        out.same.add((c, x));
      } else {
        out.counted.add(c);
      }
    }
  }
  return out;
}
