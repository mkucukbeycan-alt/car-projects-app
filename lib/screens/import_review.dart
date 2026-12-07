// The re-import preview (ADR-3): what an Excel import would change in a
// car, and your choices. Undecided means untouched.
import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../reimport.dart';
import '../theme.dart';
import '../widgets.dart';

const _kindName = {
  XlKind.cost: 'Cost',
  XlKind.budget: 'Budget line',
  XlKind.maint: 'Maintenance',
  XlKind.job: 'Job',
};

const _fieldName = {
  'item': 'Item',
  'title': 'Title',
  'tutar': 'Amount',
  'tutarF': 'Formula',
  'pb': 'Currency',
  'tarih': 'Date',
  'type': 'Type',
  'project': 'Project tag',
  'budget': 'Counts against budget line',
  'no': 'No',
  'cancelled': 'Cancelled',
  'spentManual': 'Spent (typed)',
  'group': 'Group',
  'every': 'Interval',
  'years': 'Every (years)',
  'km': 'Every (km)',
  'lines': 'Lines',
};

String _show(String field, Object? v) {
  if (v == null || (v is String && v.isEmpty)) return '—';
  if (field == 'tarih' && v is String) return fmtD(v);
  if (v is List) return '${v.length} line(s)';
  if (v is num) return nf(v, v % 1 == 0 ? 0 : 2);
  return '$v';
}

String rowLabel(RowPlan r) {
  final d = r.excel.isEmpty ? r.app ?? const {} : r.excel;
  final no = d['no'];
  return [
    _kindName[r.kind],
    if (no != null) 'No $no',
    if (d['tarih'] != null) fmtD('${d['tarih']}'),
    r.title,
  ].join(' · ');
}

/// The preview sections for [plan]. [onChanged] runs after each choice.
List<Widget> importReview(
  BuildContext context,
  ReimportPlan plan,
  ReimportChoices ch,
  List<String> Function(XlKind kind, String id) linkedFrom,
  VoidCallback onChanged,
) {
  final added = plan.withStatus(RowStatus.added).toList();
  final same = plan.withStatus(RowStatus.same).length;
  final matched = plan.withStatus(RowStatus.matched).toList();
  final uncertain = plan.withStatus(RowStatus.uncertain).toList();
  final gone = plan.withStatus(RowStatus.gone).toList();
  final fromExcel = [
    for (final r in matched)
      for (final d in r.diffs)
        if (!d.needsChoice) (r, d),
  ];
  final choose = [
    for (final r in matched)
      for (final d in r.choices) (r, d),
  ];
  final renumbered = plan.rows.where((r) => r.renumbered).toList();

  void setAll(bool? excel) {
    for (final (r, d) in choose) {
      final k = '${r.docId}/${d.field}';
      excel == null ? ch.fields.remove(k) : ch.fields[k] = excel;
    }
    onChanged();
  }

  Widget diffTile(RowPlan r, FieldDiff d) {
    final k = '${r.docId}/${d.field}';
    final v = ch.fields[k];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_fieldName[d.field] ?? d.field}'
            '${d.kind == DiffKind.conflict ? ' · changed in both' : ''}',
            style: const TextStyle(color: PL.muted, fontSize: 12),
          ),
          Text(
            'App: ${_show(d.field, d.app)}\nExcel: ${_show(d.field, d.excel)}'
            '${d.kind == DiffKind.conflict ? '\nLast import: ${_show(d.field, d.base)}' : ''}',
          ),
          const SizedBox(height: 4),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Later')),
              ButtonSegment(value: 1, label: Text('Keep app')),
              ButtonSegment(value: 2, label: Text('Take Excel')),
            ],
            selected: {
              v == null
                  ? 0
                  : v
                  ? 2
                  : 1,
            },
            onSelectionChanged: (s) {
              switch (s.first) {
                case 0:
                  ch.fields.remove(k);
                case 1:
                  ch.fields[k] = false;
                case 2:
                  ch.fields[k] = true;
              }
              onChanged();
            },
          ),
        ],
      ),
    );
  }

  return [
    const SectionTitle('What changes in this car'),
    Text(
      [
        '${added.length} new',
        '$same unchanged',
        '${fromExcel.length} value(s) updated from Excel',
        '${choose.length + uncertain.length} to review',
        '${gone.length} in the app but no longer in Excel (kept)',
      ].join(' · '),
    ),
    const Padding(
      padding: EdgeInsets.only(top: 6),
      child: Text(
        'Links, deals and notes set in the app are never changed by an '
        'import. Anything you leave on "Later" stays as it is in the app and '
        'is listed again next time.',
        style: TextStyle(color: PL.muted, fontSize: 12),
      ),
    ),
    if (choose.isNotEmpty) ...[
      SectionTitle('Differences to decide (${choose.length})'),
      Wrap(
        spacing: 8,
        children: [
          TextButton(
            onPressed: () => setAll(false),
            child: const Text('Keep app for all'),
          ),
          TextButton(
            onPressed: () => setAll(true),
            child: const Text('Take Excel for all'),
          ),
          TextButton(
            onPressed: () => setAll(null),
            child: const Text('All later'),
          ),
        ],
      ),
      for (final r in {for (final (r, _) in choose) r})
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(rowLabel(r)),
          subtitle: Text(
            '${r.choices.length} difference(s)'
            '${r.choices.every((d) => ch.fields.containsKey('${r.docId}/${d.field}')) ? ' · decided' : ''}',
          ),
          children: [for (final d in r.choices) diffTile(r, d)],
        ),
    ],
    if (uncertain.isNotEmpty) ...[
      SectionTitle('Same record? (${uncertain.length})'),
      const Text(
        'Same place in the sheet, but it now says something else (or several '
        'records share it). Nothing is written until you say.',
        style: TextStyle(color: PL.muted, fontSize: 12),
      ),
      for (final r in uncertain)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(rowLabel(r)),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'App: ${r.app?['item'] ?? r.app?['title'] ?? ''} · '
                '${_show('tarih', r.app?['tarih'])} · '
                '${_show('tutar', r.app?['tutar'])} ${r.app?['pb'] ?? ''}\n'
                'Excel: ${r.title} · ${_show('tarih', r.excel['tarih'])} · '
                '${_show('tutar', r.excel['tutar'])} ${r.excel['pb'] ?? ''}',
              ),
              const SizedBox(height: 4),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('Later')),
                  ButtonSegment(value: 1, label: Text('Same')),
                  ButtonSegment(value: 2, label: Text('Different: add')),
                ],
                selected: {
                  ch.confirmed.contains(r.docId)
                      ? 1
                      : ch.addAsNew.contains(r.inId)
                      ? 2
                      : 0,
                },
                onSelectionChanged: (s) {
                  ch.confirmed.remove(r.docId);
                  ch.addAsNew.remove(r.inId);
                  if (s.first == 1) ch.confirmed.add(r.docId);
                  if (s.first == 2) ch.addAsNew.add(r.inId);
                  onChanged();
                },
              ),
              if (ch.confirmed.contains(r.docId))
                for (final d in r.choices) diffTile(r, d),
            ],
          ),
        ),
    ],
    if (gone.isNotEmpty) ...[
      SectionTitle('In the app, not in Excel any more (${gone.length})'),
      const Text(
        'Kept unless you tick them. Records that something links to cannot '
        'be deleted here.',
        style: TextStyle(color: PL.muted, fontSize: 12),
      ),
      for (final r in gone)
        if (linkedFrom(r.kind, r.docId) case final why)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(rowLabel(r)),
            subtitle: why.isNotEmpty
                ? Text('Kept: used by ${_usedBy(why)}')
                : const Text('Delete it'),
            value: why.isEmpty && ch.delete.contains(r.docId),
            onChanged: why.isNotEmpty
                ? null
                : (on) {
                    on == true
                        ? ch.delete.add(r.docId)
                        : ch.delete.remove(r.docId);
                    onChanged();
                  },
          ),
    ],
    if (renumbered.isNotEmpty)
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text('Moved in the sheet (${renumbered.length})'),
        subtitle: const Text(
          'Found by what they say: same record, new No or position',
        ),
        children: [
          for (final r in renumbered)
            ListTile(
              dense: true,
              title: Text(rowLabel(r)),
              subtitle: Text('Now ${r.srcKey}'),
            ),
        ],
      ),
    if (fromExcel.isNotEmpty)
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text('Updated from Excel (${fromExcel.length})'),
        subtitle: const Text('Changed in Excel only since the last import'),
        children: [
          for (final (r, d) in fromExcel)
            ListTile(
              dense: true,
              title: Text(rowLabel(r)),
              subtitle: Text(
                '${_fieldName[d.field] ?? d.field}: '
                '${_show(d.field, d.app)} → ${_show(d.field, d.excel)}',
              ),
            ),
        ],
      ),
    if (added.isNotEmpty)
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text('New (${added.length})'),
        children: [
          for (final r in added)
            ListTile(dense: true, title: Text(rowLabel(r))),
        ],
      ),
  ];
}

/// "2 inventory parts and a Work done line" from what links to a record.
String _usedBy(List<String> why) {
  final n = <String, int>{};
  for (final w in why) {
    n[w] = (n[w] ?? 0) + 1;
  }
  return [
    for (final MapEntry(:key, :value) in n.entries)
      value == 1 ? key : '$value × ${key.replaceFirst(RegExp(r'^an? '), '')}',
  ].join(', ');
}
