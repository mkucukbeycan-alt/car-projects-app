// Protected deletion and source-key claims (v0.22.2, audit IV-01…IV-05).
// Pure helpers: no Firestore here, so they can be unit-tested. The Store
// uses them in its transactions.
import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'models.dart';
import 'reimport.dart';

/// The field a protected deletion puts on each record it is about to
/// delete: `{run, at, by}`. Every reader ignores it.
const markField = 'deleting';

/// How long a mark protects a record. After that it is stale: link writes
/// ignore it and no deletion acts on it; Data checks offers Finish (with
/// fresh protection and validation) or Cancel.
const markTtl = Duration(minutes: 10);

/// A protected deletion's mark on a record.
class Mark {
  final String run;
  final int at; // milliseconds since epoch, device clock
  final String by;
  const Mark(this.run, this.at, this.by);

  static Mark? of(Map<String, dynamic>? record) {
    final m = record?[markField];
    if (m is! Map) return null;
    return Mark(
      '${m['run'] ?? ''}',
      (m['at'] as num?)?.toInt() ?? 0,
      '${m['by'] ?? ''}',
    );
  }

  Map<String, dynamic> toMap() => {'run': run, 'at': at, 'by': by};

  /// Whether this mark still protects its record: its run is still running
  /// ([runStatus] of the run's log, null when the log is missing) and it is
  /// younger than [ttl].
  bool live({
    required int now,
    required String? runStatus,
    Duration ttl = markTtl,
  }) => runStatus == 'running' && now - at < ttl.inMilliseconds;
}

/// The key of a library item as a link target.
String libKey(String id) => 'library:$id';

/// Stage 3 link targets that are not Excel-owned records: an inventory
/// part, a shelf item, a garage cost, a work item, a notebook entry.
String itemKey(String id) => 'item:$id';
String shelfKey(String id) => 'shelf:$id';
String gcostKey(String id) => 'gcost:$id';
String wishKey(String car, String id) => 'wish:$car:$id';
String noteKey(String car, String id) => 'note:$car:$id';

/// What a record points at, as target keys ([refKey] for Excel-owned
/// records, [libKey] for library items), each with a short description of
/// the record pointing. One list for both directions: the deletion check
/// ([incomingAll]) and the link guard (added links of a save) read it, so
/// they cannot drift apart.
///
/// [kind]: 'cost', 'wish', 'job', 'maint', 'item', 'shelf', 'library',
/// 'car'. [car] is the record's own car ('' for garage-wide records);
/// [carIds] every car, for library items linked to the whole garage.
Map<String, String> outgoingLinks(
  String kind,
  String car,
  Map<String, dynamic> d, {
  Iterable<String> carIds = const [],
}) {
  final out = <String, String>{};
  void add(XlKind k, String c, Object? id, String what) {
    final s = '${id ?? ''}';
    if (c.isEmpty || s.isEmpty) return;
    out[refKey(k, c, s)] = what;
  }

  switch (kind) {
    case 'cost':
      add(XlKind.budget, car, d['budget'], 'a cost');
    case 'wish':
      add(XlKind.budget, car, d['budget'], 'planned work');
      add(XlKind.job, car, d['job'], 'planned work');
      // Stage 3: parts needed and what the work waits for.
      for (final n in (d['needs'] as List?) ?? const []) {
        if (n is! Map) continue;
        for (final id in (n['items'] as List?) ?? const []) {
          if ('$id'.isNotEmpty) out[itemKey('$id')] = 'a part needed';
        }
        final sh = '${n['shelf'] ?? ''}';
        if (sh.isNotEmpty) out[shelfKey(sh)] = 'a part needed';
      }
      for (final w in (d['waitFor'] as List?) ?? const []) {
        if (w is! Map || '${w['id'] ?? ''}'.isEmpty || car.isEmpty) continue;
        out[w['kind'] == 'note'
                ? noteKey(car, '${w['id']}')
                : wishKey(car, '${w['id']}')] =
            'planned work waiting for it';
      }
    case 'job':
      for (final ln in (d['lines'] as List?) ?? const []) {
        if (ln is Map) {
          for (final id in (ln['costIds'] as List?) ?? const []) {
            final s = '$id';
            if (s.startsWith('@garage:')) {
              out[gcostKey(s.substring(8))] = 'a Work done line';
            } else {
              add(XlKind.cost, car, id, 'a Work done line');
            }
          }
        }
      }
      for (final p in (d['parts'] as List?) ?? const []) {
        if (p is Map && '${p['item'] ?? ''}'.isNotEmpty) {
          out[itemKey('${p['item']}')] = 'a Work done record';
        }
      }
      for (final id in (d['maint'] as List?) ?? const []) {
        add(XlKind.maint, car, id, 'a Work done record');
      }
    case 'maint':
      for (final x in (d['doneMoved'] as List?) ?? const []) {
        final t = '$x';
        final i = t.lastIndexOf('→');
        if (i >= 0) {
          add(XlKind.job, car, t.substring(i + 1), 'a maintenance tick');
        }
      }
    case 'item':
      // Its cost moved to the garage at sale: the car's purchase it was
      // made from still counts against the move (owner 2026-12-08).
      if (d['xfer'] is Map) {
        final x = d['xfer'] as Map;
        add(XlKind.cost, '${x['car'] ?? ''}', x['cost'], 'an inventory part');
      }
      if (d['costCar'] == garageLedger) {
        // Stage 3: made from a garage cost.
        final g = '${d['cost'] ?? ''}';
        if (g.isNotEmpty) out[gcostKey(g)] = 'an inventory part';
      } else {
        add(
          XlKind.cost,
          '${d['costCar'] ?? ''}',
          d['cost'],
          'an inventory part',
        );
      }
    case 'shelf':
      // A garage cost is not an Excel-owned record: nothing to guard.
      if (d['costCar'] != garageLedger) {
        add(XlKind.cost, '${d['costCar'] ?? ''}', d['cost'], 'a shelf item');
      }
    case 'library':
      final cs = [for (final c in (d['cars'] as List?) ?? const []) '$c'];
      for (final c in cs.isEmpty ? carIds : cs) {
        for (final id in (d['jobs'] as List?) ?? const []) {
          add(XlKind.job, c, id, 'a library document');
        }
      }
    case 'car':
      for (final l in (d['spec'] as List?) ?? const []) {
        if (l is! Map) continue;
        for (final e in (l['evidence'] as List?) ?? const []) {
          final s = '$e';
          if (s.startsWith('lib:') && s.length > 4) {
            out[libKey(s.substring(4))] =
                'Factory vs now evidence (${l['key'] ?? ''})';
          }
        }
      }
  }
  return out;
}

/// Target keys that [after] links to and [before] did not: only these
/// need the link guard.
Set<String> addedLinks(
  String kind,
  String car,
  Map<String, dynamic>? before,
  Map<String, dynamic> after, {
  Iterable<String> carIds = const [],
}) {
  final was = before == null
      ? const <String>{}
      : outgoingLinks(kind, car, before, carIds: carIds).keys.toSet();
  return outgoingLinks(
    kind,
    car,
    after,
    carIds: carIds,
  ).keys.where((k) => !was.contains(k)).toSet();
}

/// One record pointing at another: what it is, and which record
/// (`kind:car:id`, [sourceKey]).
class LinkFrom {
  final String what;
  final String source;
  const LinkFrom(this.what, this.source);
}

/// The key of a pointing record, for [DelTarget]-style exclusions.
String sourceKey(String kind, String car, String id) => '$kind:$car:$id';

/// Everything that links to anything: target key → who points at it.
/// [records] are (kind, car, id, data) from every collection.
Map<String, List<LinkFrom>> incomingAll(
  Iterable<(String, String, String, Map<String, dynamic>)> records, {
  Iterable<String> carIds = const [],
}) {
  final out = <String, List<LinkFrom>>{};
  for (final (kind, car, id, d) in records) {
    for (final MapEntry(:key, :value) in outgoingLinks(
      kind,
      car,
      d,
      carIds: carIds,
    ).entries) {
      out
          .putIfAbsent(key, () => [])
          .add(LinkFrom(value, sourceKey(kind, car, id)));
    }
  }
  return out;
}

// ---------------- source-key claims (IV-02) ----------------

/// The document id of the claim on source key [key] of kind [k]: the same
/// on every device, never derived from a record id.
String claimIdOf(XlKind k, String key) =>
    sha1.convert(utf8.encode('${k.name}|$key')).toString();

/// The source key a record stands for: its stored `srcKey`, or for records
/// imported before Phase 2 the key the matcher derives.
String recordKeyOf(XlKind k, Map<String, dynamic> d) =>
    '${d['srcKey'] ?? ''}'.isNotEmpty ? '${d['srcKey']}' : srcKeyOf(k, d);

/// The record ids a claim holds: its primary `record` and the records the
/// owner approved as separate (`also`).
List<String> claimMembers(Map<String, dynamic>? claim) => [
  if ('${claim?['record'] ?? ''}'.isNotEmpty) '${claim!['record']}',
  for (final x in (claim?['also'] as List?) ?? const []) '$x',
];

/// What to do with a claim when a record is written.
sealed class ClaimStep {
  const ClaimStep();
}

/// Write the claim as [data] (create or replace).
class ClaimSet extends ClaimStep {
  final Map<String, dynamic> data;
  const ClaimSet(this.data);
}

/// Nothing to change.
class ClaimKeep extends ClaimStep {
  const ClaimKeep();
}

/// The key is held by [holders], valid records of another run: the new
/// record must not be written.
class ClaimTaken extends ClaimStep {
  final List<String> holders;
  const ClaimTaken(this.holders);
}

/// Claim [key] (kind [k]) for record [docId], written by import run [run].
/// [claim] is the stored claim (null: none); [valid] the members of it that
/// still exist and still stand for [key].
///
/// - A new record ([isNew]) takes a free key. A key held by valid records
///   of another run is taken, unless the owner approved this row as a
///   separate record ([separate]); then it joins `also`. Records written by
///   the same run join `also` (a workbook with two rows of one key stays
///   as it imported before).
/// - An existing record (an update) never fails: it becomes the holder of
///   a free key, or joins the holders.
ClaimStep claimFor({
  required XlKind k,
  required String key,
  required String docId,
  required String run,
  required bool isNew,
  required bool separate,
  required Map<String, dynamic>? claim,
  required Set<String> valid,
}) {
  final others = valid.where((id) => id != docId).toList();
  Map<String, dynamic> fresh() => {
    'kind': k.name,
    'key': key,
    'record': docId,
    'also': const <String>[],
    'run': run,
  };
  if (others.isEmpty) {
    // Free (or held only by this record): this record holds it.
    if (claim != null &&
        '${claim['record'] ?? ''}' == docId &&
        claimMembers(claim).every((m) => m == docId || !valid.contains(m))) {
      return const ClaimKeep();
    }
    return ClaimSet(fresh());
  }
  if (valid.contains(docId)) return const ClaimKeep();
  if (isNew && !separate && '${claim?['run'] ?? ''}' != run) {
    return ClaimTaken(others);
  }
  // Joins the holders; members no longer valid are dropped, so the key
  // stays held exactly while a valid member remains.
  final primary = valid.contains('${claim?['record'] ?? ''}')
      ? '${claim!['record']}'
      : others.first;
  return ClaimSet({
    'kind': k.name,
    'key': key,
    'record': primary,
    'also': [
      for (final m in others)
        if (m != primary) m,
      docId,
    ],
    'run': '${claim?['run'] ?? run}',
  });
}

/// The claim on [key] after record [docId] leaves it (deleted, or now
/// stands for another key): null = delete the claim. The other valid
/// members keep the key; one of them becomes the primary record.
Map<String, dynamic>? claimWithout(
  Map<String, dynamic> claim,
  String docId,
  Set<String> valid,
) {
  final rest = [
    for (final m in claimMembers(claim))
      if (m != docId && valid.contains(m)) m,
  ];
  if (rest.isEmpty) return null;
  return {...claim, 'record': rest.first, 'also': rest.skip(1).toList()};
}

// ---------------- unchanged-since-marked ----------------

/// A fingerprint of a record as stored, its deletion mark left out: a
/// protected deletion records it when it marks the record and deletes only
/// if the record still gives the same value.
String recordHash(Map<String, dynamic> d) {
  Object? canon(Object? v) {
    if (v is Map) {
      final keys = [for (final k in v.keys) '$k']..sort();
      return {
        for (final k in keys)
          if (k != markField) k: canon(v[k]),
      };
    }
    if (v is List) return [for (final x in v) canon(x)];
    if (v is num || v is bool || v is String || v == null) {
      // 2 and 2.0 are the same stored number.
      return v is double && v == v.roundToDouble() && v.abs() < 1e15
          ? v.toInt()
          : v;
    }
    return '$v';
  }

  return sha1.convert(utf8.encode(jsonEncode(canon(d)))).toString();
}
