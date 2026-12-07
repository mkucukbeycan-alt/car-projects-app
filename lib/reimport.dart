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

  /// Excel changed a job's lines and some cost links added in the app
  /// cannot be carried over with certainty: you choose (audit ARC-09).
  linksAtRisk,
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

  /// Other app records this row may be, when several share its source key
  /// (audit ARC-15). Each is a plan against that record; the owner picks.
  final List<RowPlan> alternatives;

  /// Names this sheet row within the plan, also when two rows carry the
  /// same id or key; its alternatives share it (audit BB-02).
  final String rowId;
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
    this.alternatives = const [],
    this.rowId = '',
  });

  RowPlan withAlternatives(List<RowPlan> alts) => RowPlan(
    kind: kind,
    status: status,
    inId: inId,
    docId: docId,
    excel: excel,
    app: app,
    diffs: diffs,
    renumbered: renumbered,
    srcKey: srcKey,
    fp: fp,
    alternatives: alts,
    rowId: rowId,
  );

  /// This plan and its alternatives: one per candidate record.
  List<RowPlan> get candidates => [this, ...alternatives];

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
  /// [fieldKey] -> true = take Excel's value, false = keep the app's; car
  /// settings use [SettingPlan.choiceKey].
  final Map<String, bool> fields = {};

  /// Uncertain rows: which app record each one is, by row ([RowPlan.rowId]
  /// -> docId). One row's answer never counts for another (audit BB-02).
  final Map<String, String> picked = {};

  /// Uncertain rows you said are a different record: added as new (rowId).
  final Set<String> addAsNew = {};

  /// Gone rows you chose to delete (docId). Only unlinked ones are offered.
  final Set<String> delete = {};

  /// Job lines you take from Excel although cost links would be removed:
  /// your separate acknowledgment, by [fieldKey] (audit BB-05).
  final Set<String> linksAck = {};

  /// Row [r] is app record [docId] (null: undecided).
  void pick(RowPlan r, String? docId) {
    addAsNew.remove(r.rowId);
    docId == null ? picked.remove(r.rowId) : picked[r.rowId] = docId;
  }

  /// Row [r] is a different record: added as new (false: undecided).
  void setNew(RowPlan r, bool on) {
    picked.remove(r.rowId);
    on ? addAsNew.add(r.rowId) : addAsNew.remove(r.rowId);
  }

  String? pickOf(RowPlan r) => picked[r.rowId];
  bool isNew(RowPlan r) => addAsNew.contains(r.rowId);
}

/// The choices key of field [f] of [r]. A candidate of an uncertain row is
/// named by its row and record together, so a choice made for one row
/// never applies to another row offered the same record (audit BB-02).
String fieldKey(RowPlan r, String f) => r.status == RowStatus.uncertain
    ? '${r.rowId}>${r.docId}/$f'
    : '${r.docId}/$f';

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
  final pending = <(String, Map<String, dynamic>)>[];

  for (final (i, raw) in sheet.indexed) {
    final r = remap(raw);
    final rowId = '${k.name}#$i';
    final key = srcKeyOf(k, r), fp = fpOf(k, r);
    final same = [
      for (final a in byKey[key] ?? const <AppRecord>[])
        if (!used.contains(a.id)) a,
    ];
    if (same.isEmpty) {
      pending.add((rowId, r));
      continue;
    }
    final exact = [
      for (final a in same)
        if (fpApp(a) == fp) a,
    ];
    if (exact.length == 1 || (same.length == 1 && exact.isEmpty)) {
      final a = exact.isNotEmpty ? exact.first : same.first;
      used.add(a.id);
      out.add(_row(k, r, a, key, fp, rowId, uncertain: exact.isEmpty));
    } else {
      // Several records share the key and none or several say the same:
      // every candidate is offered and the owner picks one (audit ARC-15).
      final cands = exact.isNotEmpty ? exact : same;
      final a = cands.first;
      used.add(a.id);
      final first = _row(k, r, a, key, fp, rowId, uncertain: true);
      out.add(
        first.withAlternatives([
          for (final c in cands.skip(1))
            _row(k, r, c, key, fp, rowId, uncertain: true),
        ]),
      );
    }
  }

  // Rows whose source key is new: the same content under a new key (e.g. a
  // renumbered No) when exactly one unmatched record says the same.
  for (final (rowId, r) in pending) {
    final key = srcKeyOf(k, r), fp = fpOf(k, r);
    final same = [
      for (final a in cands)
        if (!used.contains(a.id) && fpApp(a) == fp) a,
    ];
    final sheetSame = pending.where((x) => fpOf(k, x.$2) == fp).length;
    if (same.length == 1 && sheetSame == 1) {
      used.add(same.first.id);
      out.add(_row(k, r, same.first, key, fp, rowId, renumbered: true));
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
          rowId: rowId,
        ),
      );
    }
  }

  // A record offered as a candidate of an uncertain row is not "gone":
  // it may well be that row (audit ARC-15).
  final offered = {
    for (final r in out)
      for (final c in r.alternatives) c.docId,
  };
  for (final a in cands) {
    if (used.contains(a.id) || offered.contains(a.id)) continue;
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
        rowId: '${k.name}#gone:${a.id}',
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
  String fp,
  String rowId, {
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
      final risky =
          f == 'lines' &&
          !mergeLineLinks(
            ex is List ? ex : const [],
            ap is List ? ap : const [],
          ).safe;
      diffs.add(
        FieldDiff(
          f,
          ap,
          ex,
          base[f],
          risky ? DiffKind.linksAtRisk : DiffKind.fromExcel,
        ),
      );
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
    rowId: rowId,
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

  /// Records this write links to because the sheet says so (a cost's
  /// budget line, a job line's costs), as written. Links carried over from
  /// the app are not in it (audit BB-03).
  final Set<String> deps;
  const XlWrite(
    this.kind,
    this.docId,
    this.data, [
    this.clear = const [],
    this.deps = const {},
  ]);
}

/// The key of a record in [ImportApply.expected].
String xlRecordKey(XlKind k, String docId) => '${k.name}/$docId';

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
  final a = importApply(plan, choices, newId: newId);
  return (a.writes, a.deletes);
}

/// What an import writes, and what it leaves out and why (audit ARC-15).
class ImportApply {
  final List<XlWrite> writes;
  final List<(XlKind, String)> deletes;

  /// Rows left out: "row: reason".
  final List<String> skipped;

  /// Each record written or deleted ([xlRecordKey]) as it must still be
  /// when the write lands: the record the preview showed, or null for a
  /// new record that must not exist yet (audit BB-04).
  final Map<String, Map<String, dynamic>?> expected;
  const ImportApply(
    this.writes,
    this.deletes,
    this.skipped, [
    this.expected = const {},
  ]);
}

/// The writes for [plan] with your [choices], checked at apply time (audit
/// ARC-15, BB-02, BB-03, BB-05):
/// - an uncertain row is written only to the one record you picked for
///   that row, or as new when you said so; undecided, it is left out. A
///   record picked for two rows, or one another row already updates, is
///   written by neither of them (one row, one record);
/// - a row whose record changed since the preview ([current] differs from
///   what the preview saw, or a new row whose source key now exists,
///   [keyTaken]) is left out and listed "changed since the preview";
/// - two rows aimed at the same record: the second is left out;
/// - a row that points at a left-out row (a cost at its budget line, a
///   job line at its cost) is left out too, so no link goes to the wrong or
///   a missing record; rows that do not depend on it go ahead;
/// - references the sheet makes to an uncertain row follow the record you
///   picked. Links that were already in the app (carried over to the new
///   lines) are never redirected (BB-03);
/// - job lines that would lose cost links are taken only with your
///   separate acknowledgment ([ReimportChoices.linksAck]); without it the
///   lines stay as they are and the row says so (BB-05).
ImportApply importApply(
  ReimportPlan plan,
  ReimportChoices choices, {
  String Function()? newId,
  Map<String, dynamic>? Function(XlKind kind, String docId)? current,
  bool Function(XlKind kind, String srcKey)? keyTaken,
}) {
  final writes = <XlWrite>[];
  final deletes = <(XlKind, String)>[];
  final skipped = <String>[];
  final expected = <String, Map<String, dynamic>?>{};
  final blocked = <String>{}; // planned doc ids left out
  final redirect = <String, String>{}; // planned doc id -> record written
  final targets = <String>{};

  // One row, one record (BB-02): what each record is claimed by.
  final claims = <String, int>{};
  for (final r in plan.rows) {
    if (r.status == RowStatus.same || r.status == RowStatus.matched) {
      claims['${r.kind.name}/${r.docId}'] = 99; // the row that matched it
    }
  }
  for (final r in plan.withStatus(RowStatus.uncertain)) {
    final p = choices.picked[r.rowId];
    if (p == null || choices.addAsNew.contains(r.rowId)) continue;
    final k = '${r.kind.name}/$p';
    claims[k] = (claims[k] ?? 0) + 1;
  }

  String label(RowPlan r) =>
      '${xlSheet[r.kind]} ${r.excel['no'] ?? ''} ${r.title}'.trim();
  bool stale(RowPlan r) =>
      current != null &&
      r.app != null &&
      !sameValue(current(r.kind, r.docId), r.app);
  void skip(RowPlan r, String why, [String? id]) {
    blocked.add(id ?? r.docId);
    skipped.add('${label(r)}: $why');
  }

  Map<String, dynamic> fresh(RowPlan r) => {
    for (final e in r.excel.entries)
      if (e.key != 'id' && e.value != null) e.key: e.value,
    'src': 'xlsx',
    'srcKey': r.srcKey,
    'fp': r.fp,
    'xl': _owned(r.kind, r.excel),
  };

  // Rows that point at others: rewrite the sheet's links to the record
  // actually written, or leave the row out when what it points at was left
  // out. Only the sheet's own links: a link carried over from the app
  // names a record the owner chose and stays exactly as it is (BB-03).
  XlWrite? resolve(RowPlan r, XlWrite w) {
    final d = {...w.data};
    final deps = <String>{};
    String? bad;
    final b = '${d['budget'] ?? ''}';
    if (b.isNotEmpty) {
      if (blocked.contains(b)) bad = 'its budget line was left out';
      d['budget'] = redirect[b] ?? b;
      deps.add('${XlKind.budget.name}/${d['budget']}');
    }
    if (d['lines'] is List) {
      final exLines = [
        for (final e in (r.excel['lines'] as List?) ?? const [])
          if (e is Map) e,
      ];
      final lines = <Object?>[];
      for (final (i, l) in (d['lines'] as List).indexed) {
        if (l is Map && l['costIds'] is List) {
          final fromSheet = i < exLines.length
              ? {for (final id in (exLines[i]['costIds'] as List?) ?? []) '$id'}
              : const <String>{};
          final out = <String>[];
          for (final id in [for (final x in l['costIds'] as List) '$x']) {
            if (!fromSheet.contains(id)) {
              out.add(id); // the app's own link: untouched
              continue;
            }
            if (blocked.contains(id)) {
              bad ??= 'a cost on one of its lines was left out';
            }
            final to = redirect[id] ?? id;
            deps.add('${XlKind.cost.name}/$to');
            out.add(to);
          }
          lines.add({...l, 'costIds': out});
        } else {
          lines.add(l);
        }
      }
      d['lines'] = lines;
    }
    if (bad != null) {
      skip(r, bad, w.docId);
      return null;
    }
    if (!targets.add('${w.kind.name}/${w.docId}')) {
      skip(r, 'another row already updates the same record', w.docId);
      return null;
    }
    return XlWrite(w.kind, w.docId, d, w.clear, deps);
  }

  void held(RowPlan r, List<String> notes) {
    for (final n in notes) {
      skipped.add('${label(r)}: $n');
    }
  }

  for (final r in plan.rows) {
    switch (r.status) {
      case RowStatus.added:
        if (keyTaken != null && keyTaken(r.kind, r.srcKey)) {
          skip(r, 'changed since the preview (added meanwhile), run it again');
        } else if (resolve(r, XlWrite(r.kind, r.docId, fresh(r)))
            case final w?) {
          writes.add(w);
          expected[xlRecordKey(r.kind, w.docId)] = null;
        }
      case RowStatus.gone:
        if (!choices.delete.contains(r.docId)) break;
        if (stale(r)) {
          skip(r, 'changed since the preview, run it again');
        } else {
          deletes.add((r.kind, r.docId));
          expected[xlRecordKey(r.kind, r.docId)] = r.app;
          blocked.add(r.docId);
        }
      case RowStatus.uncertain:
        final want = choices.picked[r.rowId];
        if (choices.addAsNew.contains(r.rowId) && newId != null) {
          final id = newId();
          redirect[r.docId] = id;
          if (resolve(r, XlWrite(r.kind, id, fresh(r))) case final w?) {
            writes.add(w);
            expected[xlRecordKey(r.kind, id)] = null;
          } else {
            blocked.add(r.docId);
          }
        } else if (want == null) {
          skip(r, 'not decided which record it is');
        } else if (r.candidates.where((c) => c.docId == want).firstOrNull
            case final c?) {
          final n = claims['${r.kind.name}/$want'] ?? 0;
          if (n > 1) {
            skip(
              r,
              n >= 99
                  ? 'the record you picked is already matched to another '
                        'row; nothing written'
                  : 'the record you picked is picked for another row too; '
                        'neither is written',
            );
            continue;
          }
          redirect[r.docId] = c.docId;
          final notes = <String>[];
          if (stale(c)) {
            skip(c, 'changed since the preview, run it again');
            blocked.add(r.docId);
          } else if (resolve(c, _merge(c, choices, notes)) case final w?) {
            writes.add(w);
            expected[xlRecordKey(c.kind, c.docId)] = c.app;
            held(c, notes);
          } else {
            blocked.add(r.docId);
          }
        } else {
          skip(r, 'the record picked is not one this row could be');
        }
      case RowStatus.same || RowStatus.matched:
        final notes = <String>[];
        if (stale(r)) {
          skip(r, 'changed since the preview, run it again');
        } else if (resolve(r, _merge(r, choices, notes)) case final w?) {
          writes.add(w);
          expected[xlRecordKey(r.kind, r.docId)] = r.app;
          held(r, notes);
        }
    }
  }
  return ImportApply(writes, deletes, skipped, expected);
}

XlWrite _merge(RowPlan r, ReimportChoices choices, [List<String>? notes]) {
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
    final pick = d.needsChoice ? choices.fields[fieldKey(r, f)] : true;
    if (pick == null) continue; // undecided: untouched, listed again
    if (pick && f == 'lines') {
      // Cost links added in the app stay on the lines Excel still has
      // (audit ARC-09). Links that would be removed need a separate
      // acknowledgment (BB-05): without it the lines stay as they are.
      final m = mergeLineLinks(
        ex is List ? ex : const [],
        (app['lines'] as List?) ?? const [],
      );
      if (!m.safe && !choices.linksAck.contains(fieldKey(r, f))) {
        notes?.add(
          'lines not updated: Excel\'s lines would remove '
          '${m.lost.length + m.ambiguous.length} cost link(s); confirm that '
          'separately to take them',
        );
        continue;
      }
      take(f);
      if (data['lines'] is List) data['lines'] = m.lines;
      xl[f] = ex;
      continue;
    }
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

/// What carrying the app's cost links over to Excel's job lines gives
/// (audit ARC-09).
class LineMerge {
  final List<Map<String, dynamic>> lines; // Excel's lines, links carried
  final List<String> lost; // linked app lines Excel no longer has
  final List<String> ambiguous; // linked lines whose text is not unique
  const LineMerge(this.lines, this.lost, this.ambiguous);
  bool get safe => lost.isEmpty && ambiguous.isEmpty;
}

/// Excel's job [excelLines] with the cost links (`costIds`) of the app's
/// lines carried over, only where it is certain (audit ARC-09): exactly one
/// linked app line and exactly one Excel line say the same text. Repeated
/// texts are never guessed: they are listed as [LineMerge.ambiguous] and
/// their links are not carried. Linked app lines Excel no longer has are
/// listed as [LineMerge.lost].
LineMerge mergeLineLinks(List excelLines, List appLines) {
  String norm(Object? v) =>
      '${v ?? ''}'.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
  final ex = [
    for (final e in excelLines)
      if (e is Map) Map<String, dynamic>.from(e),
  ];
  final app = [
    for (final l in appLines)
      if (l is Map) Map<String, dynamic>.from(l),
  ];
  int count(List<Map<String, dynamic>> l, String t) =>
      l.where((x) => norm(x['item']) == t).length;
  final lost = <String>[], ambiguous = <String>[];
  final carry = <String, List>{};
  for (final l in app) {
    final ids = l['costIds'];
    if (ids is! List || ids.isEmpty) continue;
    final t = norm(l['item']);
    final inEx = count(ex, t);
    if (inEx == 0) {
      lost.add('${l['item'] ?? ''}');
    } else if (inEx > 1 || count(app, t) > 1) {
      ambiguous.add('${l['item'] ?? ''}');
    } else {
      carry[t] = ids;
    }
  }
  return LineMerge(
    [
      for (final m in ex)
        if (((m['costIds'] as List?)?.isEmpty ?? true) &&
            carry.containsKey(norm(m['item'])))
          {...m, 'costIds': carry[norm(m['item'])]}
        else
          m,
    ],
    lost,
    ambiguous.toSet().toList(),
  );
}

/// Car settings an import may set (audit ARC-09).
const xlSettingFields = ['faiz', 'margin', 'stopaj'];

/// What happens to one car setting on re-import (audit ARC-09).
enum SettingCase {
  /// Same in both, or the workbook holds no value: nothing changes.
  same,

  /// Edited in the app only (Excel as at the last import): the app's value
  /// stays (owner decision, 17:24Z).
  appOnly,

  /// Changed in Excel only: written only when you confirm.
  excelOnly,

  /// Changed on both sides, or no baseline to tell: you choose.
  conflict,

  /// The car has no value yet: Excel's is written.
  fill,
}

class SettingPlan {
  final String field;
  final Object? app, excel, base;
  final SettingCase kind;
  const SettingPlan(this.field, this.app, this.excel, this.base, this.kind);
  bool get needsChoice =>
      kind == SettingCase.excelOnly || kind == SettingCase.conflict;

  /// The choices key: true = take Excel's value.
  String get choiceKey => 'car/$field';
}

/// The three-way plan for the car settings (audit ARC-09), with the
/// baseline `xlSettings` the last import stored. A setting the workbook
/// does not hold ([excel] value null, e.g. withholding today) never
/// changes. [car] is the stored car map, null for a new car.
List<SettingPlan> settingsPlan(
  Map<String, dynamic>? car,
  Map<String, Object?> excel,
) {
  final base = car?['xlSettings'] is Map
      ? Map<String, dynamic>.from(car!['xlSettings'] as Map)
      : const <String, dynamic>{};
  SettingCase kind(String f) {
    final ex = excel[f], ap = car?[f];
    if (ex == null || sameValue(ap, ex)) return SettingCase.same;
    if (ap == null) return SettingCase.fill;
    if (!base.containsKey(f)) return SettingCase.conflict;
    final appChanged = !sameValue(ap, base[f]);
    final xlChanged = !sameValue(ex, base[f]);
    if (appChanged && xlChanged) return SettingCase.conflict;
    if (appChanged) return SettingCase.appOnly;
    return SettingCase.excelOnly;
  }

  return [
    for (final f in xlSettingFields)
      SettingPlan(f, car?[f], excel[f], base[f], kind(f)),
  ];
}

/// The setting values to write for [plan] and your [choices] (only those
/// to change), and the new baseline.
(Map<String, dynamic>, Map<String, dynamic>) settingsWrites(
  List<SettingPlan> plan,
  ReimportChoices choices,
) {
  final out = <String, dynamic>{};
  final base = <String, dynamic>{};
  for (final s in plan) {
    final undecided = s.needsChoice && !choices.fields.containsKey(s.choiceKey);
    // Undecided: the baseline stays, so it is asked again next time.
    if (s.excel != null && !undecided) base[s.field] = s.excel;
    final take = switch (s.kind) {
      SettingCase.fill => true,
      SettingCase.excelOnly ||
      SettingCase.conflict => choices.fields[s.choiceKey] == true,
      _ => false,
    };
    if (take) out[s.field] = s.excel;
  }
  return (out, base);
}

/// The settings you reviewed ([reviewed], the preview's plan) checked
/// against the car as it is now, [carNow] (audit BB-01). A setting whose
/// value or last-import baseline changed after the preview is neither
/// written nor re-baselined: it is returned in the third list and asked
/// again next time. Nothing is worked out again from the current car, so
/// what is written is exactly what you confirmed.
(Map<String, dynamic>, Map<String, dynamic>, List<String>) settingsApply(
  List<SettingPlan> reviewed,
  Map<String, dynamic>? carNow,
  ReimportChoices choices,
) {
  final (w, base) = settingsWrites(reviewed, choices);
  final baseNow = carNow?['xlSettings'] is Map
      ? Map<String, dynamic>.from(carNow!['xlSettings'] as Map)
      : const <String, dynamic>{};
  final stale = <String>[];
  for (final s in reviewed) {
    if (!w.containsKey(s.field) && !base.containsKey(s.field)) continue;
    if (!sameValue(carNow?[s.field], s.app) ||
        !sameValue(baseNow[s.field], s.base)) {
      w.remove(s.field);
      base.remove(s.field);
      stale.add(s.field);
    }
  }
  return (w, base, stale);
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
