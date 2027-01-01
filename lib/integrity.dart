// Data integrity (ADR plan, Phase 2): a reference checker, and the first
// previewed, logged and undoable migration (source keys on imported rows).
import 'models.dart';
import 'reimport.dart';
import 'shelf.dart' show isGarageCostId, garageIdOf;
import 'store.dart';

/// A link that points at a record that is not there.
class BrokenLink {
  final String carId;
  final String from; // e.g. "Cost: Mega fuse 175A"
  final String link; // e.g. "budget line b7"
  const BrokenLink(this.carId, this.from, this.link);
}

/// Every link between records whose target is missing: cost → budget line,
/// wish → budget line, job line → cost, photo → part (on the car and physical), Work done →
/// photo, spare part → car,
/// library item → car. Reads only.
List<BrokenLink> brokenLinks(Store st) {
  final out = <BrokenLink>[];
  final carIds = {for (final c in st.cars) c.id};
  final itemIds = {for (final i in st.items) i.id};
  for (final c in st.cars) {
    final id = c.id;
    final budgets = {for (final b in st.budgetOf(id)) b.id};
    final costs = {for (final x in st.costsOf(id)) x.id};
    final parts = {for (final b in st.buildOf(id)) b.id};
    for (final x in st.costsOf(id)) {
      if (x.budget.isNotEmpty && !budgets.contains(x.budget)) {
        out.add(BrokenLink(id, 'Cost: ${x.item}', 'budget line ${x.budget}'));
      }
    }
    final wishIds = {for (final w in st.wishOf(id)) w.id};
    for (final w in st.wishOf(id)) {
      if (w.budget.isNotEmpty && !budgets.contains(w.budget)) {
        out.add(BrokenLink(id, 'Wish: ${w.title}', 'budget line ${w.budget}'));
      }
      if (w.parent.isNotEmpty && !wishIds.contains(w.parent)) {
        out.add(BrokenLink(id, 'Wish: ${w.title}', 'package ${w.parent}'));
      }
      if (w.mergedInto.isNotEmpty && !wishIds.contains(w.mergedInto)) {
        out.add(
          BrokenLink(id, 'Wish: ${w.title}', 'merged into ${w.mergedInto}'),
        );
      }
    }
    for (final j in st.jobsOf(id)) {
      for (final l in j.lines) {
        for (final cid in l.costIds) {
          if (isGarageCostId(cid)) {
            if (!st.gcosts.any((g) => g.id == garageIdOf(cid))) {
              out.add(
                BrokenLink(id, 'Job: ${j.title} · ${l.item}', 'garage cost'),
              );
            }
            continue;
          }
          if (!costs.contains(cid)) {
            out.add(BrokenLink(id, 'Job: ${j.title} · ${l.item}', 'cost $cid'));
          }
        }
      }
    }
    // Stage 3: parts needed, what work waits for, parts in Work done.
    final shelfIds = {for (final x in st.shelf) x.id};
    final noteIds = {for (final n in st.notesOf(id)) n.id};
    for (final w in st.wishOf(id)) {
      for (final n in w.needs) {
        for (final i in n.items) {
          if (!itemIds.contains(i)) {
            out.add(
              BrokenLink(id, 'Part needed: ${w.title} · ${n.name}', 'item $i'),
            );
          }
        }
        if (n.shelf.isNotEmpty && !shelfIds.contains(n.shelf)) {
          out.add(
            BrokenLink(id, 'Part needed: ${w.title} · ${n.name}', 'shelf item'),
          );
        }
      }
      for (final (k, t) in w.waitFor) {
        if (!(k == 'note' ? noteIds : wishIds).contains(t)) {
          out.add(BrokenLink(id, 'Waits for: ${w.title}', '$k $t'));
        }
      }
    }
    for (final j in st.jobsOf(id)) {
      for (final p in j.parts) {
        if (p.item.isNotEmpty && !itemIds.contains(p.item)) {
          out.add(BrokenLink(id, 'Work done: ${j.title}', 'part ${p.item}'));
        }
        if (p.slot.isNotEmpty && !parts.contains(p.slot)) {
          out.add(
            BrokenLink(id, 'Work done: ${j.title}', 'position ${p.slot}'),
          );
        }
      }
    }
    final maint = {for (final m in st.maintOf(id)) m.id};
    for (final j in st.jobsOf(id)) {
      for (final m in j.maint) {
        if (!maint.contains(m)) {
          out.add(BrokenLink(id, 'Work done: ${j.title}', 'plan item $m'));
        }
      }
    }
    for (final l in c.spec) {
      for (final b in l.parts) {
        if (!parts.contains(b)) {
          out.add(BrokenLink(id, 'Factory vs now: ${l.key}', 'part $b'));
        }
      }
      for (final e in l.evidence) {
        if (!evidenceExists(st, id, e)) {
          out.add(BrokenLink(id, 'Factory vs now: ${l.key}', 'evidence $e'));
        }
      }
    }
    for (final p in st.photosOf(id)) {
      for (final i in p.items) {
        if (!parts.contains(i)) {
          out.add(
            BrokenLink(
              id,
              'Photo${p.caption.isEmpty ? '' : ': ${p.caption}'}',
              'part $i',
            ),
          );
        }
      }
      for (final i in p.parts) {
        if (!itemIds.contains(i)) {
          out.add(
            BrokenLink(
              id,
              'Photo${p.caption.isEmpty ? '' : ': ${p.caption}'}',
              'physical part $i',
            ),
          );
        }
      }
    }
    final photoIds = {for (final p in st.photosOf(id)) p.id};
    for (final j in st.jobsOf(id)) {
      for (final p in j.photos) {
        if (!photoIds.contains(p)) {
          out.add(BrokenLink(id, 'Work done: ${j.title}', 'photo $p'));
        }
      }
    }
  }
  for (final c in st.cars) {
    for (final b in st.buildOf(c.id)) {
      for (final i in b.items) {
        if (!itemIds.contains(i)) {
          out.add(BrokenLink(c.id, 'Part position: ${b.name}', 'item $i'));
        }
      }
    }
  }
  for (final i in st.items) {
    if (i.carId.isNotEmpty && !carIds.contains(i.carId)) {
      out.add(BrokenLink('', 'Part: ${i.name}', 'car ${i.carId}'));
    }
    if (i.slot.isNotEmpty && !st.buildOf(i.carId).any((b) => b.id == i.slot)) {
      out.add(BrokenLink(i.carId, 'Part: ${i.name}', 'position ${i.slot}'));
    }
    if (i.cost.isNotEmpty &&
        (i.costCar == garageLedger
            ? !st.gcosts.any((g) => g.id == i.cost)
            : !st.costsOf(i.costCar).any((c) => c.id == i.cost))) {
      out.add(BrokenLink(i.costCar, 'Part: ${i.name}', 'purchase ${i.cost}'));
    }
  }
  for (final x in st.shelf) {
    if (x.garageBought && !st.gcosts.any((g) => g.id == x.cost)) {
      out.add(BrokenLink('', 'Shelf: ${x.name}', 'garage cost ${x.cost}'));
    }
    for (final u in x.uses) {
      if (!carIds.contains(u.car)) {
        out.add(BrokenLink('', 'Shelf: ${x.name}', 'use on car ${u.car}'));
      }
    }
  }
  for (final p in st.parts) {
    if (p.carId.isNotEmpty && !carIds.contains(p.carId)) {
      out.add(BrokenLink('', 'Spare part: ${p.name}', 'car ${p.carId}'));
    }
  }
  for (final l in st.library) {
    for (final c in l.cars) {
      if (!carIds.contains(c)) {
        out.add(BrokenLink('', 'Library: ${l.title}', 'car $c'));
      }
    }
  }
  return out;
}

/// One record the migration would change.
class KeyStep {
  final String carId;
  final XlKind kind;
  final String docId;
  final String srcKey, fp;
  const KeyStep(this.carId, this.kind, this.docId, this.srcKey, this.fp);
  String get path => '$carId/${kind.name}/$docId';
}

/// What the source-key migration would do: [steps] get `srcKey` and `fp`
/// (two new fields, nothing else changes); [skipped] share a key with
/// another record of the same car, so they are listed, never guessed.
class KeyPreview {
  final List<KeyStep> steps;
  final List<(KeyStep, String)> skipped;
  const KeyPreview(this.steps, this.skipped);
}

/// Works out source keys for imported records that have none yet. Records
/// already carrying a key are left alone, so running it again is safe.
KeyPreview previewSourceKeys(Store st) {
  final steps = <KeyStep>[];
  final skipped = <(KeyStep, String)>[];
  for (final c in st.cars) {
    final kinds = <XlKind, List<(String, Map<String, dynamic>)>>{
      XlKind.cost: [for (final x in st.costsOf(c.id)) (x.id, x.data)],
      XlKind.budget: [for (final x in st.budgetOf(c.id)) (x.id, x.data)],
      XlKind.maint: [for (final x in st.maintOf(c.id)) (x.id, x.data)],
      XlKind.job: [for (final x in st.jobsOf(c.id)) (x.id, x.data)],
    };
    for (final MapEntry(key: k, value: recs) in kinds.entries) {
      final imported = [
        for (final (id, d) in recs)
          if (d['src'] == 'xlsx') (id, d),
      ];
      // Keys in use: stored ones, and the ones this run would write.
      final count = <String, int>{};
      for (final (_, d) in imported) {
        final key = '${d['srcKey'] ?? ''}'.isNotEmpty
            ? '${d['srcKey']}'
            : srcKeyOf(k, d);
        count[key] = (count[key] ?? 0) + 1;
      }
      for (final (id, d) in imported) {
        if ('${d['srcKey'] ?? ''}'.isNotEmpty) continue;
        final s = KeyStep(c.id, k, id, srcKeyOf(k, d), fpOf(k, d));
        if (count[s.srcKey]! > 1) {
          skipped.add((s, 'another ${k.name} record has the same key'));
        } else {
          steps.add(s);
        }
      }
    }
  }
  return KeyPreview(steps, skipped);
}

/// A finished migration, from users/{uid}/migrations.
/// Batches of 400 writes needed for [ops] writes.
int batchesFor(int ops) => (ops + 399) ~/ 400;

class MigrationLog {
  final String id;
  final Map<String, dynamic> data;
  final String kind;
  final String at;
  final String status; // as stored: running, done, undone, partly undone…
  final List<String> paths; // carId/kind/docId
  final int skipped;

  /// Audit ARC-08: how many batches the run needs, and which landed
  /// (`ok`) or were rejected (`failed`). Null for runs logged before.
  final int? batches;
  final List<int> ok, failed;

  /// Ids a copy left out because the target already had them (ARC-13).
  final List<String> clashes;

  /// What each record looked like when the run wrote it (ARC-07), by id.
  final Map<String, Map<String, dynamic>> snap;

  MigrationLog(this.id, Map<String, dynamic> m)
    : data = m,
      kind = '${m['kind'] ?? ''}',
      at = '${m['at'] ?? ''}',
      status = '${m['status'] ?? ''}',
      paths = [for (final p in (m['paths'] as List?) ?? const []) '$p'],
      skipped = (m['skipped'] as num?)?.toInt() ?? 0,
      batches = (m['batches'] as num?)?.toInt(),
      ok = {for (final x in (m['ok'] as List?) ?? const []) (x as num).toInt()}
          .toList(),
      failed = {
        for (final x in (m['failed'] as List?) ?? const []) (x as num).toInt(),
      }.toList(),
      clashes = [for (final x in (m['clashes'] as List?) ?? const []) '$x'],
      snap = {
        if (m['snap'] is Map)
          for (final MapEntry(:key, :value) in (m['snap'] as Map).entries)
            if (value is Map) '$key': Map<String, dynamic>.from(value),
      };

  /// What happened to the run (audit ARC-08): done (every batch on the
  /// server), pending (not all confirmed yet), partial (some batches
  /// rejected after others landed), failed (none landed), or the stored
  /// undo status. Runs logged before this read their stored status.
  String get state {
    if (status.contains('undone')) return status;
    final n = batches;
    if (n == null) return status;
    final okN = ok.where((i) => i < n).length;
    if (okN >= n) return 'done';
    final bad = failed.where((i) => !ok.contains(i)).length;
    if (bad > 0) return okN == 0 ? 'failed' : 'partial';
    return 'pending';
  }

  /// Whether some of its writes may be on the server (so an undo is
  /// offered).
  bool get canUndo => state == 'done' || state == 'partial';
}

/// Splits a logged path back into its parts.
(String, XlKind, String)? parseStepPath(String p) {
  final s = p.split('/');
  if (s.length != 3) return null;
  final k = XlKind.values.where((x) => x.name == s[1]);
  return k.isEmpty ? null : (s[0], k.first, s[2]);
}

/// Whether evidence reference [ref] ('doc:', 'photo:', 'lib:') of car
/// [carId] points at a record that exists.
bool evidenceExists(Store st, String carId, String ref) {
  final i = ref.indexOf(':');
  if (i < 1) return false;
  final id = ref.substring(i + 1);
  return switch (ref.substring(0, i)) {
    'doc' => st.docsOf(carId).any((x) => x.id == id),
    'photo' => st.photosOf(carId).any((x) => x.id == id),
    'lib' => st.library.any((x) => x.id == id),
    _ => false,
  };
}

// ---------------- documents into the library (ADR-9, Phase 4b) ----------------

/// The copy of one car's own documents into the garage library.
class DocCopyPlan {
  final String carId;

  /// Library id (= the car document's id) → what will be stored.
  final Map<String, Map<String, dynamic>> toCopy;

  /// Car documents already copied (a library item points back to them).
  final List<String> copied;

  /// Ids already used by another library item: left out, listed.
  final List<String> clashes;

  const DocCopyPlan(this.carId, this.toCopy, this.copied, this.clashes);
  bool get isEmpty => toCopy.isEmpty;
}

String legacyDocPath(String car, String id) => 'garage/$car/docs/$id';

/// Plans the copy of [carDocs] (the car's own documents) into [library],
/// keeping each id, every field and the same file. Adds the car link and
/// where it came from.
DocCopyPlan docCopyPlan(
  String car,
  List<CarDoc> carDocs,
  List<LibraryItem> library,
) {
  final lib = {for (final l in library) l.id: l};
  final toCopy = <String, Map<String, dynamic>>{};
  final copied = <String>[], clashes = <String>[];
  for (final d in carDocs) {
    final path = legacyDocPath(car, d.id);
    final have = lib[d.id];
    if (have == null) {
      toCopy[d.id] = {
        ...d.data,
        'cars': [car],
        'legacy': path,
      };
    } else if (have.legacy == path) {
      copied.add(d.id);
    } else {
      clashes.add(d.id);
    }
  }
  return DocCopyPlan(car, toCopy, copied, clashes);
}
