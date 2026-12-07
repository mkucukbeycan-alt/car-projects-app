// Excel re-import as a reviewed three-way merge (ADR-2, ADR-3; audit
// RSK-01). Pure functions: no Firestore here, so every rule is testable.
//
// Identity
// - A record's Firestore id never changes and is never derived again from
//   a sheet. Old ids (x102, b5, m3, jm1) stay as they are and are opaque.
// - Each imported record carries `srcKey` (where in the workbook it came
//   from) and `fp` (a fingerprint of what it says). Rows are matched by
//   those, never by document id or row position.
// - Records imported before this have no stored srcKey: it is worked out
//   from their own fields, the same way as for a sheet row.
//
// Merge, field by field, for the fields a sheet owns ([xlFields])
// - Excel changed, the app did not: Excel's value is taken.
// - The app changed, Excel did not: the app's value stays.
// - Both changed: a conflict. You choose; until you do, the app's value
//   stays and the row stays listed.
// - No baseline yet (first import after this change): every difference is
//   listed side by side and nothing is assumed. Undecided = untouched.
// Fields a sheet does not own (links set in the app, deals, notes) are
// never written. Rows gone from the sheet are listed, not deleted.

enum XlKind { budget, cost, maint, job }

const xlSheet = {
  XlKind.cost: 'Harcamalar',
  XlKind.budget: 'Bütçe',
  XlKind.maint: 'Bakım_Planı',
  XlKind.job: 'Yapılanlar',
};

/// The fields each sheet owns. A baseline (`xl`) is kept for these.
const xlFields = {
  XlKind.cost: [
    'item',
    'tutar',
    'tutarF',
    'pb',
    'tarih',
    'type',
    'project',
    'budget',
    'no',
  ],
  XlKind.budget: [
    'item',
    'tutar',
    'tutarF',
    'pb',
    'cancelled',
    'spentManual',
    'project',
    'no',
  ],
  XlKind.maint: ['item', 'group', 'every', 'years', 'km', 'planned'],
  XlKind.job: ['tarih', 'title', 'type', 'lines'],
};

/// Bookkeeping from the sheet: kept up to date, never shown as a change.
const xlQuiet = {
  XlKind.cost: ['row'],
  XlKind.budget: <String>[],
  XlKind.maint: ['ord'],
  XlKind.job: ['ord'],
};

String _n(Object? s) =>
    '${s ?? ''}'.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

String _amt(Object? v) => v is num ? v.toDouble().toStringAsFixed(2) : '';

/// Where a row came from in its workbook. Costs and budget lines use their
/// typed No; the other sheets have no number, so their content names them.
String srcKeyOf(XlKind k, Map<String, dynamic> r) {
  final no = r['no'];
  return switch (k) {
    XlKind.cost =>
      no is num
          ? 'Harcamalar/No ${no.toInt()}'
          : 'Harcamalar/${r['tarih'] ?? ''}/${_n(r['item'])}',
    XlKind.budget =>
      no is num ? 'Bütçe/No ${no.toInt()}' : 'Bütçe/${_n(r['item'])}',
    XlKind.maint => 'Bakım_Planı/${_n(r['group'])}/${_n(r['item'])}',
    XlKind.job =>
      'Yapılanlar/${r['type'] ?? ''}/${r['tarih'] ?? ''}/${_n(r['title'])}',
  };
}

/// What a row says, to tell whether a matched row is still the same thing.
String fpOf(XlKind k, Map<String, dynamic> r) => switch (k) {
  XlKind.cost => '${r['tarih'] ?? ''}|${_amt(r['tutar'])}|${r['pb'] ?? ''}',
  XlKind.budget => '${_n(r['item'])}|${r['pb'] ?? ''}',
  XlKind.maint => '${_n(r['item'])}|${_n(r['every'])}',
  XlKind.job => '${r['tarih'] ?? ''}|${_n(r['title'])}',
};

/// Same value, as stored: null and '' and [] are all "nothing", and
/// numbers compare by value (10 == 10.0).
bool sameValue(Object? a, Object? b) {
  bool empty(Object? x) =>
      x == null ||
      (x is String && x.isEmpty) ||
      (x is List && x.isEmpty) ||
      (x is Map && x.isEmpty) ||
      x == false;
  if (empty(a) && empty(b)) return true;
  if (a is num && b is num) return (a - b).abs() < 1e-9;
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!sameValue(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    final keys = {...a.keys, ...b.keys};
    return keys.every((k) => sameValue(a[k], b[k]));
  }
  return a == b;
}

enum DiffKind {
  /// Excel changed, the app did not: Excel's value is taken.
  fromExcel,

  /// Both changed since the last import: you choose.
  conflict,

  /// No baseline yet and they differ: you choose.
  noBaseline,
}

class FieldDiff {
  final String field;
  final Object? app, excel, base;
  final DiffKind kind;
  const FieldDiff(this.field, this.app, this.excel, this.base, this.kind);
  bool get needsChoice => kind != DiffKind.fromExcel;
}

enum RowStatus {
  /// Not in the app yet: added.
  added,

  /// Matched, nothing to change (the baseline may still be recorded).
  same,

  /// Matched; Excel's changes are taken and any differences listed.
  matched,

  /// Same source key but it now says something else (e.g. No 102 has
  /// another date or amount), or several records share the key: is it the
  /// same record? Nothing is written unless you say so.
  uncertain,

  /// In the app from an earlier import, no longer in the sheet. Kept.
  gone,
}

class RowPlan {
  final XlKind kind;
  final RowStatus status;
  final String inId; // the id the sheet parser gave ('' for gone rows)
  final String docId; // the record it is written to
  final Map<String, dynamic> excel; // sheet values, links remapped
  final Map<String, dynamic>? app; // the record as it is, when matched
  final List<FieldDiff> diffs;
  final bool renumbered; // matched by fingerprint, source key moved
  final String srcKey, fp;
  const RowPlan({
    required this.kind,
    required this.status,
    required this.inId,
    required this.docId,
    required this.excel,
    this.app,
    this.diffs = const [],
    this.renumbered = false,
    required this.srcKey,
    required this.fp,
  });

  String get title =>
      '${(excel.isEmpty ? app : excel)?[kind == XlKind.job ? 'title' : 'item'] ?? ''}';
  List<FieldDiff> get choices => [
    for (final d in diffs)
      if (d.needsChoice) d,
  ];
}

/// A record of this car as stored, for matching.
class AppRecord {
  final String id;
  final Map<String, dynamic> data;
  const AppRecord(this.id, this.data);
  bool get fromExcel => data['src'] == 'xlsx' || data['srcKey'] != null;
}

/// What you decided in the preview. A field you did not decide keeps the
/// app's value and stays listed next time.
class ReimportChoices {
  /// docId/field -> true = take Excel's value, false = keep the app's.
  final Map<String, bool> fields = {};

  /// Uncertain rows you confirmed as the same record (docId).
  final Set<String> confirmed = {};

  /// Uncertain rows you said are a different record: added as new (inId).
  final Set<String> addAsNew = {};

  /// Gone rows you chose to delete (docId). Only unlinked ones are offered.
  final Set<String> delete = {};
}

class ReimportPlan {
  final List<RowPlan> rows;
  const ReimportPlan(this.rows);
  Iterable<RowPlan> of(XlKind k) => rows.where((r) => r.kind == k);
  Iterable<RowPlan> withStatus(RowStatus s) => rows.where((r) => r.status == s);
  int get toReview =>
      rows.where((r) => r.status == RowStatus.uncertain).length +
      rows.fold(0, (n, r) => n + r.choices.length);
}

/// Matches the sheet rows of one kind to the app's records.
List<RowPlan> _match(
  XlKind k,
  List<Map<String, dynamic>> sheet,
  List<AppRecord> app,
  String Function() newId,
  Map<String, dynamic> Function(Map<String, dynamic>) remap,
) {
  final out = <RowPlan>[];
  final cands = [
    for (final a in app)
      if (a.fromExcel) a,
  ];
  String keyOf(AppRecord a) => '${a.data['srcKey'] ?? ''}'.isNotEmpty
      ? '${a.data['srcKey']}'
      : srcKeyOf(k, a.data);
  String fpApp(AppRecord a) => fpOf(k, a.data);
  final byKey = <String, List<AppRecord>>{};
  for (final a in cands) {
    byKey.putIfAbsent(keyOf(a), () => []).add(a);
  }
  final used = <String>{};
  final pending = <Map<String, dynamic>>[];

  for (final raw in sheet) {
    final r = remap(raw);
    final key = srcKeyOf(k, r), fp = fpOf(k, r);
    final same = [
      for (final a in byKey[key] ?? const <AppRecord>[])
        if (!used.contains(a.id)) a,
    ];
    if (same.isEmpty) {
      pending.add(r);
      continue;
    }
    final exact = [
      for (final a in same)
        if (fpApp(a) == fp) a,
    ];
    if (exact.length == 1 || (same.length == 1 && exact.isEmpty)) {
      final a = exact.isNotEmpty ? exact.first : same.first;
      used.add(a.id);
      out.add(_row(k, r, a, key, fp, uncertain: exact.isEmpty));
    } else {
      // Several records share the key and none or several say the same.
      final a = (exact.isNotEmpty ? exact : same).first;
      used.add(a.id);
      out.add(_row(k, r, a, key, fp, uncertain: true));
    }
  }

  // Rows whose source key is new: the same content under a new key (e.g. a
  // renumbered No) when exactly one unmatched record says the same.
  for (final r in pending) {
    final key = srcKeyOf(k, r), fp = fpOf(k, r);
    final same = [
      for (final a in cands)
        if (!used.contains(a.id) && fpApp(a) == fp) a,
    ];
    final sheetSame = pending.where((x) => fpOf(k, x) == fp).length;
    if (same.length == 1 && sheetSame == 1) {
      used.add(same.first.id);
      out.add(_row(k, r, same.first, key, fp, renumbered: true));
    } else {
      out.add(
        RowPlan(
          kind: k,
          status: RowStatus.added,
          inId: '${r['id'] ?? ''}',
          docId: newId(),
          excel: r,
          srcKey: key,
          fp: fp,
        ),
      );
    }
  }

  for (final a in cands) {
    if (used.contains(a.id)) continue;
    out.add(
      RowPlan(
        kind: k,
        status: RowStatus.gone,
        inId: '',
        docId: a.id,
        excel: const {},
        app: a.data,
        srcKey: keyOf(a),
        fp: fpApp(a),
      ),
    );
  }
  return out;
}

RowPlan _row(
  XlKind k,
  Map<String, dynamic> r,
  AppRecord a,
  String key,
  String fp, {
  bool uncertain = false,
  bool renumbered = false,
}) {
  final xl = a.data['xl'];
  final base = xl is Map ? xl : const {};
  final diffs = <FieldDiff>[];
  for (final f in xlFields[k]!) {
    final ex = r[f], ap = a.data[f];
    if (sameValue(ex, ap)) continue;
    if (!base.containsKey(f)) {
      diffs.add(FieldDiff(f, ap, ex, null, DiffKind.noBaseline));
    } else if (sameValue(ap, base[f])) {
      diffs.add(FieldDiff(f, ap, ex, base[f], DiffKind.fromExcel));
    } else if (sameValue(ex, base[f])) {
      // Changed in the app only: kept, nothing to show.
    } else {
      diffs.add(FieldDiff(f, ap, ex, base[f], DiffKind.conflict));
    }
  }
  return RowPlan(
    kind: k,
    status: uncertain
        ? RowStatus.uncertain
        : diffs.isEmpty
        ? RowStatus.same
        : RowStatus.matched,
    inId: '${r['id'] ?? ''}',
    docId: a.id,
    excel: r,
    app: a.data,
    diffs: diffs,
    renumbered: renumbered,
    srcKey: key,
    fp: fp,
  );
}

/// Plans a re-import of one workbook into one car. [newId] gives ids for
/// added records (Firestore auto ids in the app).
ReimportPlan planReimport({
  required List<Map<String, dynamic>> budgets,
  required List<Map<String, dynamic>> costs,
  required List<Map<String, dynamic>> maint,
  required List<Map<String, dynamic>> jobs,
  required List<AppRecord> appBudgets,
  required List<AppRecord> appCosts,
  required List<AppRecord> appMaint,
  required List<AppRecord> appJobs,
  required String Function() newId,
}) {
  Map<String, dynamic> same(Map<String, dynamic> r) => r;
  final b = _match(XlKind.budget, budgets, appBudgets, newId, same);
  // The sheet's own ids (b7, x102) become the records they resolved to.
  final budgetId = {
    for (final r in b)
      if (r.inId.isNotEmpty) r.inId: r.docId,
  };
  final c = _match(XlKind.cost, costs, appCosts, newId, (r) {
    final l = '${r['budget'] ?? ''}';
    return l.isEmpty ? r : {...r, 'budget': budgetId[l] ?? l};
  });
  final costId = {
    for (final r in c)
      if (r.inId.isNotEmpty) r.inId: r.docId,
  };
  final m = _match(XlKind.maint, maint, appMaint, newId, same);
  final j = _match(XlKind.job, jobs, appJobs, newId, (r) {
    final lines = r['lines'];
    if (lines is! List) return r;
    return {
      ...r,
      'lines': [
        for (final l in lines)
          if (l is Map && l['costIds'] is List)
            {
              ...l,
              'costIds': [
                for (final id in l['costIds'] as List) costId['$id'] ?? '$id',
              ],
            }
          else
            l,
      ],
    };
  });
  return ReimportPlan([...b, ...c, ...m, ...j]);
}

/// One record to write: [data] is merged into the record (fields not in it
/// are left alone); [clear] lists fields to remove.
class XlWrite {
  final XlKind kind;
  final String docId;
  final Map<String, dynamic> data;
  final List<String> clear;
  const XlWrite(this.kind, this.docId, this.data, [this.clear = const []]);
}

/// The baseline: every field the sheet owns, null when it had no value.
/// (A field missing from `xl` has no baseline yet.)
Map<String, dynamic> _owned(XlKind k, Map<String, dynamic> r) => {
  for (final f in xlFields[k]!) f: r[f],
};

/// The writes for [plan] with your [choices]. Nothing outside the sheet's
/// own fields is written, so links and notes added in the app stay.
(List<XlWrite>, List<(XlKind, String)>) reimportWrites(
  ReimportPlan plan,
  ReimportChoices choices, {
  String Function()? newId,
}) {
  final writes = <XlWrite>[];
  final deletes = <(XlKind, String)>[];
  Map<String, dynamic> fresh(RowPlan r) => {
    for (final e in r.excel.entries)
      if (e.key != 'id' && e.value != null) e.key: e.value,
    'src': 'xlsx',
    'srcKey': r.srcKey,
    'fp': r.fp,
    'xl': _owned(r.kind, r.excel),
  };
  for (final r in plan.rows) {
    switch (r.status) {
      case RowStatus.added:
        writes.add(XlWrite(r.kind, r.docId, fresh(r)));
      case RowStatus.gone:
        if (choices.delete.contains(r.docId)) deletes.add((r.kind, r.docId));
      case RowStatus.uncertain:
        if (choices.addAsNew.contains(r.inId) && newId != null) {
          writes.add(XlWrite(r.kind, newId(), fresh(r)));
        } else if (choices.confirmed.contains(r.docId)) {
          writes.add(_merge(r, choices));
        }
      case RowStatus.same || RowStatus.matched:
        writes.add(_merge(r, choices));
    }
  }
  return (writes, deletes);
}

XlWrite _merge(RowPlan r, ReimportChoices choices) {
  final app = r.app ?? const {};
  final old = app['xl'];
  final xl = <String, dynamic>{if (old is Map) ...old.cast<String, dynamic>()};
  final data = <String, dynamic>{};
  final clear = <String>[];
  void take(String f) {
    final v = r.excel[f];
    if (v == null) {
      if (app[f] != null) clear.add(f);
    } else {
      data[f] = v;
    }
  }

  final diffs = {for (final d in r.diffs) d.field: d};
  for (final f in xlFields[r.kind]!) {
    final d = diffs[f];
    final ex = r.excel[f];
    if (d == null) {
      // Same as the app, or changed in the app only: the baseline becomes
      // what Excel says now.
      xl[f] = ex;
      continue;
    }
    final pick = d.needsChoice ? choices.fields['${r.docId}/$f'] : true;
    if (pick == null) continue; // undecided: untouched, listed again
    if (pick) take(f);
    xl[f] = ex;
  }
  for (final f in xlQuiet[r.kind]!) {
    if (r.excel[f] != null) data[f] = r.excel[f];
  }
  if (r.kind == XlKind.maint) {
    // Years done: what the sheet ticks plus what was logged in the app.
    final done = {
      ...[for (final y in (app['done'] as List?) ?? const []) '$y'],
      ...[for (final y in (r.excel['done'] as List?) ?? const []) '$y'],
    }.toList()..sort();
    if (!sameValue(done, app['done'])) data['done'] = done;
  }
  return XlWrite(r.kind, r.docId, {
    ...data,
    'src': 'xlsx',
    'srcKey': r.srcKey,
    'fp': r.fp,
    'xl': xl,
  }, clear);
}

/// A record named by kind, car and id, e.g. `cost:p1:c5` (audit ARC-11):
/// a bare id alone could mean a record of another car or kind.
String refKey(XlKind k, String car, String id) => '${k.name}:$car:$id';

/// What links to Excel-owned records, in every collection (audit ARC-11):
/// refKey → what points at it. [costs], [jobs], [wishes], [maint] are by
/// car; [items] and [shelf] are the garage's inventory and shelf (each may
/// point at a purchase of any car); [library] items may point at Work done
/// records of the cars they are linked to ([libraryCars]; empty = every
/// car in [carIds]).
Map<String, List<String>> incomingLinks({
  required Iterable<String> carIds,
  Map<String, Iterable<Map<String, dynamic>>> costs = const {},
  Map<String, Iterable<Map<String, dynamic>>> jobs = const {},
  Map<String, Iterable<Map<String, dynamic>>> wishes = const {},
  Map<String, Iterable<Map<String, dynamic>>> maint = const {},
  Iterable<Map<String, dynamic>> items = const [],
  Iterable<Map<String, dynamic>> shelf = const [],
  Iterable<Map<String, dynamic>> library = const [],
}) {
  final out = <String, List<String>>{};
  void add(XlKind k, String car, Object? id, String what) {
    final s = '${id ?? ''}';
    if (car.isEmpty || s.isEmpty) return;
    out.putIfAbsent(refKey(k, car, s), () => []).add(what);
  }

  for (final MapEntry(key: car, value: l) in costs.entries) {
    for (final c in l) {
      add(XlKind.budget, car, c['budget'], 'a cost');
    }
  }
  for (final MapEntry(key: car, value: l) in wishes.entries) {
    for (final w in l) {
      add(XlKind.budget, car, w['budget'], 'planned work');
      add(XlKind.job, car, w['job'], 'planned work');
    }
  }
  for (final MapEntry(key: car, value: l) in jobs.entries) {
    for (final j in l) {
      for (final ln in (j['lines'] as List?) ?? const []) {
        if (ln is Map) {
          for (final id in (ln['costIds'] as List?) ?? const []) {
            add(XlKind.cost, car, id, 'a Work done line');
          }
        }
      }
      for (final id in (j['maint'] as List?) ?? const []) {
        add(XlKind.maint, car, id, 'a Work done record');
      }
    }
  }
  for (final MapEntry(key: car, value: l) in maint.entries) {
    for (final m in l) {
      for (final d in (m['doneMoved'] as List?) ?? const []) {
        final t = '$d';
        final i = t.lastIndexOf('→');
        if (i >= 0) {
          add(XlKind.job, car, t.substring(i + 1), 'a maintenance tick');
        }
      }
    }
  }
  for (final x in items) {
    add(XlKind.cost, '${x['costCar'] ?? ''}', x['cost'], 'an inventory part');
  }
  for (final x in shelf) {
    add(XlKind.cost, '${x['costCar'] ?? ''}', x['cost'], 'a shelf item');
  }
  for (final l in library) {
    final cs = [for (final c in (l['cars'] as List?) ?? const []) '$c'];
    for (final car in cs.isEmpty ? carIds : cs) {
      for (final id in (l['jobs'] as List?) ?? const []) {
        add(XlKind.job, car, id, 'a library document');
      }
    }
  }
  return out;
}

/// Records whose deletion would break a link: costs used by a job line,
/// budget lines a cost or a wish counts against.
Set<String> linkedIds({
  required Iterable<Map<String, dynamic>> costs,
  required Iterable<Map<String, dynamic>> jobs,
  required Iterable<Map<String, dynamic>> wishes,
}) => {
  for (final c in costs)
    if ('${c['budget'] ?? ''}'.isNotEmpty) '${c['budget']}',
  for (final w in wishes)
    if ('${w['budget'] ?? ''}'.isNotEmpty) '${w['budget']}',
  for (final j in jobs)
    for (final l in (j['lines'] as List?) ?? const [])
      if (l is Map)
        for (final id in (l['costIds'] as List?) ?? const []) '$id',
};
