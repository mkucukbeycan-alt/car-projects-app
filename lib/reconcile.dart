// Source-to-app reconciliation (Phase 7, ADR-8): how each row of a workbook
// stands against the live records, using the Phase 2 re-import engine.
// Read only: nothing here writes. Acting on a row goes through the import
// preview or the review lists, one record at a time.
import 'models.dart';
import 'packages.dart';
import 'progress.dart';
import 'reimport.dart';
import 'review.dart';

enum RecState {
  imported('Imported', 'In the app as in Excel'),
  transformed('Transformed', 'In the app, changed there since the import'),
  conflicting('Conflicting', 'Excel and the app disagree: needs your choice'),
  omitted('Omitted', 'In Excel, not in the app'),
  appOnly('App only', 'Imported earlier, no longer in Excel (kept)');

  final String label, help;
  const RecState(this.label, this.help);
}

class RecRow {
  final XlKind kind;
  final RecState state;
  final String label; // what the row is, e.g. "No 102 · Mega fuse 175A x2"
  final List<String> detail; // field: Excel → app
  const RecRow(this.kind, this.state, this.label, this.detail);
}

/// Same value for the report: amounts that differ only by the editor's
/// rounding to 4 decimals (27.62973 vs 27.6297) are the same amount.
bool sameForReport(Object? a, Object? b) {
  if (a is num && b is num) return (a - b).abs() <= 0.00005 + 1e-9;
  return sameValue(a, b);
}

String _show(Object? v) => switch (v) {
  null => '–',
  double d => d.toStringAsFixed(4).replaceFirst(RegExp(r'\.?0+$'), ''),
  List l when l.isEmpty => '–',
  List l => l.join(', '),
  String s when s.isEmpty => '–',
  _ => '$v',
};

String _labelOf(RowPlan r) {
  final m = r.excel.isNotEmpty ? r.excel : (r.app ?? const {});
  final what = '${m['item'] ?? m['title'] ?? ''}'.trim();
  final no = m['no'];
  return [
    if (no != null) 'No $no',
    if (r.kind == XlKind.job && '${m['tarih'] ?? ''}'.isNotEmpty)
      '${m['tarih']}',
    what.isEmpty ? r.srcKey : what,
  ].join(' · ');
}

/// Every row of [plan], classified.
List<RecRow> reconcile(ReimportPlan plan) => [
  for (final r in plan.rows) _classify(r),
];

RecRow _classify(RowPlan r) {
  final label = _labelOf(r);
  switch (r.status) {
    case RowStatus.added:
      return RecRow(r.kind, RecState.omitted, label, const []);
    case RowStatus.gone:
      return RecRow(r.kind, RecState.appOnly, label, const []);
    case RowStatus.uncertain:
      return RecRow(r.kind, RecState.conflicting, label, [
        'Same source key, different content: is it the same record?',
      ]);
    case RowStatus.same:
    case RowStatus.matched:
      final listed = {for (final d in r.diffs) d.field};
      final app = r.app ?? const {};
      final edited = [
        for (final f in xlFields[r.kind]!)
          if (!listed.contains(f) && !sameForReport(r.excel[f], app[f]))
            '$f: Excel ${_show(r.excel[f])} → app ${_show(app[f])}',
      ];
      final diffs = [
        for (final d in r.diffs)
          if (!sameForReport(d.excel, d.app)) d,
      ];
      if (diffs.isNotEmpty) {
        return RecRow(r.kind, RecState.conflicting, label, [
          for (final d in diffs)
            '${d.field}: Excel ${_show(d.excel)} / app ${_show(d.app)}'
                '${switch (d.kind) {
                  DiffKind.noBaseline => ' (no import baseline yet)',
                  DiffKind.fromExcel => ' (Excel changed since the import)',
                  DiffKind.conflict => ' (changed on both sides)',
                  DiffKind.linksAtRisk => ' (Excel changed the lines; some cost links need a '
                      'decision)',
                }}',
          ...edited,
        ]);
      }
      return RecRow(
        r.kind,
        edited.isEmpty ? RecState.imported : RecState.transformed,
        label,
        edited,
      );
  }
}

/// Counts by kind and state.
Map<XlKind, Map<RecState, int>> recCounts(List<RecRow> rows) {
  final out = <XlKind, Map<RecState, int>>{};
  for (final r in rows) {
    final m = out.putIfAbsent(r.kind, () => {});
    m[r.state] = (m[r.state] ?? 0) + 1;
  }
  return out;
}

/// The review lists a car can have (UX-01). Each one is an existing page.
enum ReviewKind {
  readsDone,
  oldTicks,
  pricedNoWork,
  duplicates,
  purchases,
  staleLinks, // Stage 3: prerequisites or parts no longer there
}

/// The open review lists of a car, with how many flags each has. Flags,
/// not confirmed problems: one record can raise more than one. Used by the
/// reconciliation report and the dossier's review strip alike.
List<(ReviewKind, String, int)> reviewFlags({
  required List<WishItem> wishes,
  required List<MaintItem> maint,
  required List<Budget> budgets,
  required int unlinkedPurchases,
  int staleLinks = 0,
}) => [
  (
    ReviewKind.readsDone,
    'Wishlist items that read like work done',
    wishes.where(looksDone).length,
  ),
  (
    ReviewKind.oldTicks,
    'Older maintenance ticks not yet Work done',
    legacyEntries(maint).length,
  ),
  (
    ReviewKind.pricedNoWork,
    'Priced budget lines with no planned work',
    pricedWithoutWork(wishes, budgets).length,
  ),
  (
    ReviewKind.duplicates,
    'Possible duplicate planned work (same budget line)',
    duplicateCandidates(wishes).length,
  ),
  (
    ReviewKind.purchases,
    'Purchases not linked to a part or the shelf',
    unlinkedPurchases,
  ),
  (
    ReviewKind.staleLinks,
    'Planned work with a prerequisite or part no longer there',
    staleLinks,
  ),
];

/// The open review lists of a car, for the report.
Map<String, int> reviewQueue({
  required List<WishItem> wishes,
  required List<MaintItem> maint,
  required List<Budget> budgets,
  required int unlinkedPurchases,
}) => {
  for (final (_, label, n) in reviewFlags(
    wishes: wishes,
    maint: maint,
    budgets: budgets,
    unlinkedPurchases: unlinkedPurchases,
  ))
    label: n,
};

const _sheetName = {
  XlKind.cost: 'Harcamalar (costs)',
  XlKind.budget: 'Bütçe (budget)',
  XlKind.maint: 'Bakım_Planı (maintenance plan)',
  XlKind.job: 'Yapılanlar (work done)',
};

/// The report as Markdown, to share with reviewers (no amounts beyond
/// what the rows say; it is the owner's own report).
String reconcileText({
  required String car,
  required String file,
  required String today,
  required List<RecRow> rows,
  required Map<String, int> queue,
  required Map<String, int> aiRecords,
}) {
  final b = StringBuffer()
    ..writeln('# Reconciliation: $car')
    ..writeln()
    ..writeln('Workbook: $file · live app records on $today')
    ..writeln();
  final counts = recCounts(rows);
  b.writeln(
    '| Sheet | ${[for (final s in RecState.values) s.label].join(' | ')} |',
  );
  b.writeln('|---|${[for (final _ in RecState.values) '---:'].join('|')}|');
  for (final k in XlKind.values) {
    final c = counts[k] ?? const {};
    b.writeln(
      '| ${_sheetName[k]} | ${[for (final s in RecState.values) '${c[s] ?? 0}'].join(' | ')} |',
    );
  }
  for (final s in RecState.values.where((s) => s != RecState.imported)) {
    final l = rows.where((r) => r.state == s).toList();
    if (l.isEmpty) continue;
    b
      ..writeln()
      ..writeln('## ${s.label} (${l.length}): ${s.help}')
      ..writeln();
    for (final r in l) {
      b.writeln('- ${_sheetName[r.kind]!.split(' ').first}: ${r.label}');
      for (final d in r.detail) {
        b.writeln('  - $d');
      }
    }
  }
  b
    ..writeln()
    ..writeln('## Records from AI records (pasted)')
    ..writeln();
  if (aiRecords.values.every((n) => n == 0)) {
    b.writeln('None.');
  } else {
    for (final MapEntry(:key, :value) in aiRecords.entries) {
      if (value > 0) b.writeln('- $key: $value');
    }
  }
  b
    ..writeln()
    ..writeln('## Open review lists')
    ..writeln();
  for (final MapEntry(:key, :value) in queue.entries) {
    b.writeln('- $key: $value');
  }
  return b.toString();
}
