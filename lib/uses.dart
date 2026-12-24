// Parts and costs of a job in one list (owner 2026-12-24: "still confusing
// is that cost & parts/spares vs link to work done / wishlist"). A part
// and its purchase are one thing here. How they are stored has not
// changed: Work done `lines` and `parts`, wishlist `lines` and `needs`.
import 'allocation.dart';
import 'inventory.dart' show itemGroupKey;
import 'job_parts.dart' show partCostId, pieceShare;
import 'models.dart';

/// Why pieces bring no (or not all) money to a job.
enum NoMoney { none, noCost, elsewhere, otherCar }

/// What pieces of one part bring to a job from their purchases.
class PiecesMoney {
  /// Work done line maps, one per piece that brings money.
  final List<Map<String, dynamic>> lines;
  final NoMoney why;

  /// Titles of the Work done records that already count the rest.
  final List<String> paidIn;
  const PiecesMoney(this.lines, this.why, this.paidIn);

  double get sum => lines.fold(0.0, (a, l) => a + lineSum(l));
}

/// The shares of a line map, added up (one currency per line).
double lineSum(Map<String, dynamic> l) => ((l['shares'] as Map?) ?? const {})
    .values
    .fold(0.0, (a, v) => a + (v is num ? v.toDouble() : 0));

/// What [pieces] bring to a job of [car] ([jobId], '' when new), counted
/// once: nothing for a piece whose share another Work done carries, or
/// whose purchase the other [jobs] already use up. [held] is what other
/// rows of the same job take, by cost id; it is added to here.
PiecesMoney moneyOf(
  Iterable<Item> pieces, {
  required Iterable<Item> all,
  required String car,
  required double Function(String costId) whole,
  required Iterable<Job> jobs,
  String jobId = '',
  Map<String, double>? held,
}) {
  final lines = <Map<String, dynamic>>[];
  final paidIn = <String>{};
  final mine = held ?? <String, double>{};
  var why = NoMoney.none;
  for (final i in pieces) {
    if (i.cost.isEmpty) {
      if (why == NoMoney.none) why = NoMoney.noCost;
      continue;
    }
    final cid = partCostId(i, car);
    if (cid.isEmpty) {
      why = NoMoney.otherCar;
      continue;
    }
    if (i.alloc.isNotEmpty && i.alloc != jobId) {
      why = NoMoney.elsewhere;
      final j = jobs.where((j) => j.id == i.alloc).firstOrNull;
      if (j != null && j.title.trim().isNotEmpty) paidIn.add(j.title.trim());
      continue;
    }
    final amount = whole(cid);
    final share = pieceShare(i, all, amount);
    if (share <= 0) {
      if (why == NoMoney.none) why = NoMoney.noCost;
      continue;
    }
    final uses = usesOf(cid, amount, jobs, exceptJob: jobId);
    final others = uses.fold(mine[cid] ?? 0.0, (a, u) => a + u.$2);
    if (!cid.startsWith('@') && !fits(amount, others, share)) {
      why = NoMoney.elsewhere;
      for (final (j, _) in uses) {
        if (j.title.trim().isNotEmpty) paidIn.add(j.title.trim());
      }
      continue;
    }
    mine[cid] = (mine[cid] ?? 0) + share;
    lines.add({
      'item': 'Part: ${i.name}',
      'pb': i.pb,
      'costIds': [cid],
      'shares': {cid: share},
    });
  }
  return PiecesMoney(lines, why, paidIn.toList());
}

/// Whether purchase [cid] is fully told by its parts, so its cost needs no
/// row of its own next to them: the shares of all its pieces add up to it.
/// False when part of it is something else (shipping, labour).
bool toldByParts(String cid, String car, double whole, Iterable<Item> all) {
  var t = 0.0;
  var n = 0;
  for (final i in all) {
    if (partCostId(i, car) != cid) continue;
    t += pieceShare(i, all, whole);
    n++;
  }
  return n > 0 && t + allocTolerance * n >= whole;
}

/// Pieces of the same part as [like] that could be used instead of or next
/// to it: in [states], for [car] or in the workshop, not in [taken].
List<Item> sameParts(
  Item like,
  Iterable<Item> all, {
  required String car,
  required Set<String> states,
  Set<String> taken = const {},
}) {
  final key = itemGroupKey(like);
  return [
    for (final i in all)
      if (itemGroupKey(i) == key &&
          states.contains(i.state) &&
          (i.carId.isEmpty || i.carId == car) &&
          !taken.contains(i.id))
        i,
  ];
}

/// How well [text] fits the job called [title]: shared words of three
/// letters or more. Puts the likely parts and costs first.
int likeness(String title, String text) {
  Set<String> words(String s) => {
    for (final w in s.toLowerCase().split(
      RegExp(r'[^\p{L}\p{N}]+', unicode: true),
    ))
      if (w.length > 2) w,
  };
  return words(title).intersection(words(text)).length;
}

/// The day [i] was bought, from its purchase in [costs], or ''.
String boughtOn(Item i, String car, Map<String, Cost> costs) =>
    costs[partCostId(i, car)]?.tarih ?? '';
