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
  'faiz': 'Deposit interest',
  'margin': 'Profit margin',
  'stopaj': 'Withholding (stopaj)',
};

String _pct(Object? v) => v is num ? '${nf(v * 100, 1)}%' : '—';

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
  VoidCallback onChanged, {
  List<SettingPlan> settings = const [],
}) {
  final settingChoices = [
    for (final x in settings)
      if (x.needsChoice) x,
  ];
  final settingKept = [
    for (final x in settings)
      if (x.kind == SettingCase.appOnly) x,
  ];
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
  // Records another row already writes to: not offered as a candidate.
  final taken = {
    for (final r in plan.rows)
      if (r.status == RowStatus.same || r.status == RowStatus.matched) r.docId,
  };

  // Records picked for an uncertain row: not offered to another row (one
  // row, one record; audit BB-02).
  final pickedBy = <String, String>{
    for (final r in uncertain)
      if (ch.pickOf(r) case final id?) '${r.kind.name}/$id': r.rowId,
  };
  bool pickedElsewhere(RowPlan r, String docId) {
    final by = pickedBy['${r.kind.name}/$docId'];
    return by != null && by != r.rowId;
  }

  void setAll(bool? excel) {
    for (final (r, d) in choose) {
      final k = fieldKey(r, d.field);
      excel == null ? ch.fields.remove(k) : ch.fields[k] = excel;
    }
    onChanged();
  }

  Widget diffTile(RowPlan r, FieldDiff d) {
    final k = fieldKey(r, d.field);
    final v = ch.fields[k];
    final risk = d.field == 'lines'
        ? mergeLineLinks(
            d.excel is List ? d.excel as List : const [],
            d.app is List ? d.app as List : const [],
          )
        : null;
    final lossy = risk != null && !risk.safe ? risk : null;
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
          if (lossy != null)
            Text(
              [
                'Taking Excel keeps the cost links of lines that match '
                    'one to one.',
                if (lossy.lost.isNotEmpty)
                  'Lines with links that Excel no longer has: '
                      '${lossy.lost.join('; ')}.',
                if (lossy.ambiguous.isNotEmpty)
                  'Not carried over because the text repeats (never '
                      'guessed): ${lossy.ambiguous.join('; ')}.',
              ].join(' '),
              style: const TextStyle(color: PL.red, fontSize: 12),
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
          // Removing cost links needs its own confirmation (audit BB-05):
          // "Take Excel" alone leaves the lines as they are.
          if (lossy != null && v == true)
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              value: ch.linksAck.contains(k),
              onChanged: (on) {
                on == true ? ch.linksAck.add(k) : ch.linksAck.remove(k);
                onChanged();
              },
              title: Text(
                'Yes, remove ${lossy.lost.length + lossy.ambiguous.length} '
                'cost link(s) from these lines',
              ),
              subtitle: const Text(
                'Without this tick the lines stay as they are in the app.',
              ),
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
        '${choose.length + uncertain.length + settingChoices.length} to review',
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
    if (settingChoices.isNotEmpty || settingKept.isNotEmpty) ...[
      const SectionTitle('Car settings'),
      for (final x in settingKept)
        Text(
          '${_fieldName[x.field]}: your ${_pct(x.app)} stays (changed in '
          'the app; Excel says ${_pct(x.excel)}).',
          style: const TextStyle(fontSize: 13),
        ),
      for (final x in settingChoices)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${_fieldName[x.field]}'
                '${x.kind == SettingCase.excelOnly ? ' · changed in Excel' : ' · changed in both, or no earlier import to compare'}',
                style: const TextStyle(color: PL.muted, fontSize: 12),
              ),
              Text(
                'App: ${_pct(x.app)}\nExcel: ${_pct(x.excel)}'
                '${x.base == null ? '' : '\nLast import: ${_pct(x.base)}'}',
              ),
              const SizedBox(height: 4),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('Later')),
                  ButtonSegment(value: 1, label: Text('Keep app')),
                  ButtonSegment(value: 2, label: Text('Take Excel')),
                ],
                selected: {
                  switch (ch.fields[x.choiceKey]) {
                    null => 0,
                    false => 1,
                    true => 2,
                  },
                },
                onSelectionChanged: (sel) {
                  switch (sel.first) {
                    case 0:
                      ch.fields.remove(x.choiceKey);
                    case 1:
                      ch.fields[x.choiceKey] = false;
                    case 2:
                      ch.fields[x.choiceKey] = true;
                  }
                  onChanged();
                },
              ),
            ],
          ),
        ),
      const Padding(
        padding: EdgeInsets.only(top: 6),
        child: Text(
          'Withholding (stopaj) is not in the workbook, so an import never '
          'changes it. Anything on "Later" keeps the app\'s value.',
          style: TextStyle(color: PL.muted, fontSize: 12),
        ),
      ),
    ],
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
            '${r.choices.every((d) => ch.fields.containsKey(fieldKey(r, d.field))) ? ' · decided' : ''}',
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
        if (r.alternatives.isEmpty)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(rowLabel(r)),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'App: ${_recordLine(r.app)}\nExcel: ${_recordLine(r.excel)}',
                ),
                const SizedBox(height: 4),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 0, label: Text('Later')),
                    ButtonSegment(value: 1, label: Text('Same')),
                    ButtonSegment(value: 2, label: Text('Different: add')),
                  ],
                  selected: {
                    ch.pickOf(r) == r.docId
                        ? 1
                        : ch.isNew(r)
                        ? 2
                        : 0,
                  },
                  onSelectionChanged: (s) {
                    switch (s.first) {
                      case 1:
                        ch.pick(r, r.docId);
                      case 2:
                        ch.setNew(r, true);
                      default:
                        ch.pick(r, null);
                    }
                    onChanged();
                  },
                ),
                if (pickedElsewhere(r, r.docId))
                  const Text(
                    'This record is also picked for another row: neither is '
                    'written until only one row has it.',
                    style: TextStyle(color: PL.red, fontSize: 12),
                  ),
                if (ch.pickOf(r) == r.docId)
                  for (final d in r.choices) diffTile(r, d),
              ],
            ),
          )
        else
          // Several app records could be this row (audit ARC-15): you pick
          // one; nothing is written until you do.
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(rowLabel(r)),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Excel: ${_recordLine(r.excel)}\n'
                  '${r.candidates.length} records in the app could be this '
                  'row. Which one is it?',
                ),
                const SizedBox(height: 4),
                for (final c in r.candidates)
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: ch.pickOf(r) == c.docId,
                    onChanged:
                        taken.contains(c.docId) || pickedElsewhere(r, c.docId)
                        ? null
                        : (on) {
                            ch.pick(r, on == true ? c.docId : null);
                            onChanged();
                          },
                    title: Text('This one: ${_recordLine(c.app)}'),
                    subtitle: taken.contains(c.docId)
                        ? const Text('Already matched to another row')
                        : pickedElsewhere(r, c.docId)
                        ? const Text('Picked for another row')
                        : null,
                  ),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: ch.isNew(r),
                  onChanged: (on) {
                    ch.setNew(r, on == true);
                    onChanged();
                  },
                  title: const Text('None of them: add it as a new record'),
                ),
                for (final c in r.candidates)
                  if (ch.pickOf(r) == c.docId)
                    for (final d in c.choices) diffTile(c, d),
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

/// Date · amount currency · text of a record, to tell candidates apart.
String _recordLine(Map<String, dynamic>? d) {
  if (d == null) return '—';
  return [
    if (d['no'] != null) 'No ${d['no']}',
    _show('tarih', d['tarih']),
    '${_show('tutar', d['tutar'])} ${d['pb'] ?? ''}'.trim(),
    '${d['item'] ?? d['title'] ?? ''}',
  ].where((x) => x.isNotEmpty && x != '—').join(' · ');
}
