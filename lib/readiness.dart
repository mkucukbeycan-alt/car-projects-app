// Readiness of planned work (Stage 3, DB-2 + DB-3; board docs 31, 35).
// Derived on read, never stored. The first rule that applies gives the
// label; every other reason is listed under it.
//   1 Deferred                    when the chance comes / wishlist, no date
//   2 Blocked by investigation    a waitFor note still Open
//   3 Awaiting prerequisite       a waitFor work item not Done, or an
//                                 earlier milestone of a sequential project
//   4 Awaiting parts              a need not met (incl. broken links,
//                                 allocation conflicts, fit "no")
//   5 Ready                       needs recorded, all met and fit "ok"
//   6 No known blockers           needs met, some fit unsure / not checked;
//                                 or no needs and "no parts needed" set
//   7 Readiness not assessed      nothing recorded (the default)
// Physical availability and technical suitability stay apart: a part with
// fit unsure counts as in hand but never makes the work Ready.
import 'models.dart';

enum ReadyLabel {
  deferred('Deferred'),
  investigation('Blocked by investigation'),
  prerequisite('Awaiting prerequisite'),
  parts('Awaiting parts'),
  ready('Ready'),
  noBlockers('No known blockers'),
  notAssessed('Readiness not assessed');

  final String label;
  const ReadyLabel(this.label);
}

/// Item states that count as physically in hand.
const inHandStates = {'In stock', 'Removed'};

/// Every inventory item linked by an ACTIVE need, across all cars: item id
/// -> the needs that claim it, as `car/wish/k`. Two or more = conflict.
Map<String, List<String>> needClaims(Map<String, List<WishItem>> wishByCar) {
  final out = <String, List<String>>{};
  for (final MapEntry(key: car, value: list) in wishByCar.entries) {
    for (final w in list) {
      if (!w.active) continue;
      for (final n in w.needs) {
        for (final id in n.items) {
          out.putIfAbsent(id, () => []).add('$car/${w.id}/${n.k}');
        }
      }
    }
  }
  return out;
}

/// How one need stands.
class NeedState {
  final bool met;
  final String why; // '' when met; else the reason, for the list
  final int inHand;
  const NeedState(this.met, this.why, this.inHand);
}

NeedState needState(
  PartNeed n,
  Map<String, Item> items,
  Map<String, List<String>> claims, {
  Map<String, ShelfItem> shelf = const {},
}) {
  if (n.fit == 'no') return const NeedState(false, 'does not fit', 0);
  if (n.items.isEmpty) {
    if (n.shelf.isNotEmpty) {
      final s = shelf[n.shelf];
      if (s == null) return const NeedState(false, 'shelf link broken', 0);
      if (s.isUsedUp) return const NeedState(false, 'used up on the shelf', 0);
      return const NeedState(true, '', 0);
    }
    if (n.route == 'workshop') return const NeedState(true, '', 0);
    return const NeedState(false, 'not in hand', 0);
  }
  var have = 0;
  final why = <String>{};
  for (final id in n.items) {
    final i = items[id];
    if (i == null) {
      why.add('link broken');
      continue;
    }
    if ((claims[id]?.length ?? 0) > 1) {
      why.add('allocation conflict');
      continue;
    }
    if (inHandStates.contains(i.state)) {
      have++;
    } else if (i.state == 'Ordered') {
      why.add('ordered');
    } else {
      why.add('not available (${i.state.toLowerCase()})');
    }
  }
  if (have >= n.qty) return NeedState(true, '', have);
  return NeedState(
    false,
    why.isEmpty ? '$have of ${n.qty} in hand' : why.join(', '),
    have,
  );
}

class Readiness {
  final ReadyLabel label;
  final List<String> reasons;

  /// Stale links, listed under "To review" and never blocking.
  final List<String> stale;
  const Readiness(this.label, this.reasons, this.stale);
}

/// Readiness of [w] (car [car]). [wishes]: that car's work items; [notes]:
/// its notebook; [items], [shelf]: the inventory; [claims]: [needClaims]
/// over ALL cars.
Readiness readinessOf(
  WishItem w, {
  required List<WishItem> wishes,
  required List<NoteEntry> notes,
  required Map<String, Item> items,
  required Map<String, List<String>> claims,
  Map<String, ShelfItem> shelf = const {},
}) {
  final reasons = <(ReadyLabel, String)>[];
  final stale = <String>[];
  if (w.whenKind == 'opportunistic' || (w.need == 'wish' && w.due.isEmpty)) {
    reasons.add((ReadyLabel.deferred, 'when the chance comes'));
  }
  final byId = {for (final x in wishes) x.id: x};
  for (final (kind, id) in w.waitFor) {
    if (kind == 'note') {
      final n = notes.where((n) => n.id == id).firstOrNull;
      if (n == null) {
        stale.add('waits for a note that no longer exists');
      } else if (n.status == 'Open') {
        reasons.add((ReadyLabel.investigation, n.title));
      }
    } else {
      final x = byId[id];
      if (x == null) {
        stale.add('waits for work that no longer exists');
      } else if (x.status == 'Dropped' || x.status == 'Merged') {
        stale.add('waits for “${x.title}”, which is ${x.status.toLowerCase()}');
      } else if (x.status != 'Done') {
        reasons.add((ReadyLabel.prerequisite, x.title));
      }
    }
  }
  final parent = byId[w.parent];
  if (parent != null && parent.sequential) {
    for (final x in wishes) {
      if (x.parent == parent.id &&
          x.id != w.id &&
          x.ord < w.ord &&
          x.status != 'Done' &&
          x.status != 'Dropped' &&
          x.status != 'Merged') {
        reasons.add((ReadyLabel.prerequisite, x.title));
      }
    }
  }
  final needs = w.needs;
  var unsure = 0;
  for (final n in needs) {
    final s = needState(n, items, claims, shelf: shelf);
    if (!s.met) {
      reasons.add((ReadyLabel.parts, '${n.name}: ${s.why}'));
      if (s.why.contains('link broken')) stale.add('${n.name}: ${s.why}');
    } else if (n.fit != 'ok') {
      unsure++;
    }
  }
  if (reasons.isNotEmpty) {
    reasons.sort((a, b) => a.$1.index.compareTo(b.$1.index));
    return Readiness(reasons.first.$1, [for (final r in reasons) r.$2], stale);
  }
  if (needs.isEmpty) {
    return w.partsNone
        ? Readiness(ReadyLabel.noBlockers, const ['no parts needed'], stale)
        : Readiness(ReadyLabel.notAssessed, const [], stale);
  }
  return unsure == 0
      ? Readiness(ReadyLabel.ready, const [], stale)
      : Readiness(ReadyLabel.noBlockers, [
          '$unsure part${unsure == 1 ? '' : 's'}: fit not confirmed',
        ], stale);
}

/// Whether making [id] wait for [targets] would close a loop (A↔B or
/// A→B→C→A), following waitFor links between work items and the order of
/// sequential projects. Walks with a visited set.
bool waitCycle(String id, Iterable<String> targets, List<WishItem> wishes) {
  final byId = {for (final w in wishes) w.id: w};
  List<String> next(String x) {
    final w = byId[x];
    if (w == null) return const [];
    final out = [
      for (final (k, t) in w.waitFor)
        if (k == 'wish') t,
    ];
    final p = byId[w.parent];
    if (p != null && p.sequential) {
      for (final o in wishes) {
        if (o.parent == p.id && o.ord < w.ord) out.add(o.id);
      }
    }
    return out;
  }

  final seen = <String>{};
  final todo = [...targets];
  while (todo.isNotEmpty) {
    final x = todo.removeLast();
    if (x == id) return true;
    if (!seen.add(x)) continue;
    todo.addAll(next(x));
  }
  return false;
}

/// Active work items of one car with stale links (board doc 35: listed
/// under "To review on this car", never blocking): a prerequisite Dropped,
/// Merged or deleted, a waited-for note deleted, a needed part deleted.
List<WishItem> staleLinksOf(
  List<WishItem> wishes,
  List<NoteEntry> notes,
  Set<String> itemIds,
) {
  final byId = {for (final w in wishes) w.id: w};
  final noteIds = {for (final n in notes) n.id};
  return [
    for (final w in wishes)
      if (w.active &&
          (w.waitFor.any(
                (x) => x.$1 == 'note'
                    ? !noteIds.contains(x.$2)
                    : (byId[x.$2] == null ||
                          byId[x.$2]!.status == 'Dropped' ||
                          byId[x.$2]!.status == 'Merged'),
              ) ||
              w.needs.any((n) => n.items.any((i) => !itemIds.contains(i)))))
        w,
  ];
}
