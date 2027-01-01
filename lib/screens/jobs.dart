// Work done on one car (the Yapılanlar sheet, and Work done records from the
// maintenance plan): what was done, when, at what km, which plan items it
// carried out, and what it cost, line by line. Lines can point at ledger
// costs. Records are called jobs in the code (Job).
import 'package:garage_money/garage_money.dart';
import 'package:material_ui/material_ui.dart';

import '../assembly.dart' show partsOn;
import '../allocation.dart';
import '../calc.dart';
import '../duplicates.dart';
import '../edit.dart';
import '../format.dart';
import '../hdate.dart';
import '../inventory.dart' show groupName, itemGroupKey;
import '../job_parts.dart';
import '../models.dart';
import '../packages.dart' show parentChoices, pathOf;
import '../part_history.dart' show fittedOn, periodStart;
import '../store.dart';
import '../shelf.dart';
import '../theme.dart';
import '../uses.dart';
import '../widgets.dart';
import 'job_twins.dart';
import 'inventory.dart' show AddNew, TakeOff, pickPartOff;
import '../location.dart' show locText;
import 'job_photos.dart';
import 'location_picker.dart';
import 'uses_view.dart';

export '../calc.dart' show jobTotal;

class JobsTab extends StatefulWidget {
  final Car car;
  const JobsTab({super.key, required this.car});
  @override
  State<JobsTab> createState() => _JobsTabState();
}

class _JobsTabState extends State<JobsTab> {
  /// Jobs picked for merge or delete (v0.29.5): long-press starts it.
  final picked = <String>{};
  bool busy = false;

  Car get car => widget.car;

  void _toggle(Job j) => setState(() {
    if (!picked.remove(j.id)) picked.add(j.id);
  });

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final all = st.jobsOf(car.id);
    // Garage-cost parts fitted here carry a share under '@garage:' ids.
    final costs = [...st.costsOf(car.id), ...garageCostsAsCosts(st.gcosts)];
    final m = st.money;
    return Searchable(
      hint: 'Search work done',
      chips: [for (final t in CostType.values) t.label],
      builder: (q, chip) {
        final jobs = [
          for (final j in all)
            if ((chip.isEmpty || j.type.label == chip) &&
                matchesQuery(q, [
                  j.title,
                  j.note,
                  j.tarih,
                  for (final l in j.lines) l.item,
                ]))
              j,
        ];
        final twins = q.isEmpty && picked.isEmpty ? jobTwins(all).length : 0;
        final sel = [
          for (final j in all)
            if (picked.contains(j.id)) j,
        ];
        final list = ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            if (twins > 0)
              Card(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                child: ListTile(
                  leading: const Icon(Icons.content_copy, color: PL.orange),
                  title: Text(
                    twins == 1
                        ? '1 job may be listed twice'
                        : '$twins jobs may be listed twice',
                  ),
                  subtitle: const Text(
                    'A job without costs next to one that may be the same '
                    'work. Check and merge.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openPage(context, JobTwinsPage(car: car)),
                ),
              ),
            if (picked.isEmpty && jobs.length > 1)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Text(
                  'Long-press a job to select several, then merge or delete.',
                  style: TextStyle(color: PL.muted, fontSize: 12),
                ),
              ),
            for (final j in jobs)
              Card(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                color: picked.contains(j.id)
                    ? PL.red.withValues(alpha: .18)
                    : null,
                child: InkWell(
                  onLongPress: () => _toggle(j),
                  onTap: picked.isNotEmpty
                      ? () => _toggle(j)
                      : () => openPage(context, JobEditor(car: car, job: j)),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (picked.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: Icon(
                                  picked.contains(j.id)
                                      ? Icons.check_box
                                      : Icons.check_box_outline_blank,
                                  size: 22,
                                ),
                              ),
                            Expanded(
                              child: Text(
                                j.title.isEmpty ? '(no title)' : j.title,
                                style: PL.heading(18),
                              ),
                            ),
                            Text(
                              cm(jobTotal(j, car, costs, m), car.currency),
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Text(
                              [
                                j.tarih.isEmpty
                                    ? 'Date not known'
                                    : fmtD(j.tarih),
                                if (j.km != null) '${nf(j.km)} km',
                                if (jobSum(j, car, costs, m).$2 case final n
                                    when n > 0)
                                  notCounted(n),
                              ].join(' · '),
                              style: const TextStyle(
                                color: PL.muted,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Pill(j.type.label, typeColor(j.type)),
                          ],
                        ),
                        if (j.maint.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              'Plan: ${[for (final id in j.maint) st.maintOf(car.id).where((m) => m.id == id).firstOrNull?.item ?? '(removed item)'].join(', ')}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: PL.green,
                              ),
                            ),
                          ),
                        const SizedBox(height: 6),
                        for (final l in j.lines)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '• ${l.item}',
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                ),
                                if (l.costIds.isNotEmpty)
                                  const Icon(
                                    Icons.link,
                                    size: 14,
                                    color: PL.muted,
                                  ),
                                if (l.tutar != null && l.tutar != 0)
                                  Text(
                                    ' ${amt(l.tutar, l.pb)}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: PL.muted,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            if (jobs.isEmpty)
              Empty(
                all.isEmpty
                    ? 'No work done recorded yet. Import a workbook with a '
                          'Yapılanlar sheet, tick an item on the maintenance '
                          'plan, or add one with the + button.'
                    : 'Nothing matches.',
              ),
          ],
        );
        if (sel.isEmpty) return list;
        return Column(
          children: [
            Material(
              color: PL.surface2,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Cancel',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(picked.clear),
                    ),
                    Expanded(child: Text('${sel.length} selected')),
                    TextButton.icon(
                      icon: const Icon(Icons.call_merge),
                      label: const Text('Merge'),
                      onPressed: busy || sel.length < 2
                          ? null
                          : () => _merge(sel),
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Delete'),
                      onPressed: busy ? null : () => _delete(sel),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(child: list),
          ],
        );
      },
    );
  }

  /// Merge the selected jobs into the one you pick. Money lines of the
  /// others move to it; a job with parts can only be the one kept.
  Future<void> _merge(List<Job> sel) async {
    final keep = await pickJobToKeep(context, sel);
    if (keep == null || !mounted) return;
    final away = [
      for (final j in sel)
        if (j.id != keep.id) j,
    ];
    final withParts = [
      for (final j in away)
        if (j.parts.isNotEmpty) j.title,
    ];
    if (withParts.isNotEmpty) {
      snack(
        context,
        '${withParts.join(', ')} fitted or took off parts: it can only be '
        'the job everything merges into.',
      );
      return;
    }
    final moving = away.where((j) => j.lines.isNotEmpty).length;
    final excel = away.where(isExcelJob).length;
    if (!await confirm(
      context,
      'Merge ${away.length} into “${keep.title}”?',
      [
        [for (final j in away) '• ${j.title}'].join('\n'),
        'Their wording goes into the note of “${keep.title}” and they are '
            'removed from Work done.',
        if (moving > 0)
          'Their cost lines move to “${keep.title}” (the costs stay in the '
              'ledger, linked to it).',
        if (excel > 0)
          '$excel of them came from your Excel. A later Excel re-import may '
              'offer them again.',
      ].join('\n\n'),
      ok: 'Merge',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => busy = true);
    final why = await StoreScope.of(context)
        .mergeJobsChosen(car.id, away, keep);
    if (!mounted) return;
    setState(() {
      busy = false;
      if (why.isEmpty) picked.clear();
    });
    snack(
      context,
      why.isEmpty ? 'Merged into ${keep.title}.' : 'Not merged: $why',
    );
  }

  /// Delete the selected jobs, after a confirm listing them.
  Future<void> _delete(List<Job> sel) async {
    final st = StoreScope.of(context);
    final excel = sel.where(isExcelJob).length;
    final costs = sel.where((j) => j.lines.isNotEmpty).length;
    final parts = sel.where((j) => j.parts.isNotEmpty).length;
    if (!await confirm(
      context,
      'Delete ${sel.length} job${sel.length == 1 ? '' : 's'}?',
      [
        [for (final j in sel) '• ${j.title}'].join('\n'),
        if (costs > 0)
          '$costs of them have cost lines. The costs stay in the ledger; '
              'only the Work done record goes.',
        if (parts > 0)
          '$parts of them fitted or took off parts: those part events are '
              'reversed.',
        if (excel > 0)
          '$excel of them came from your Excel. A later Excel re-import may '
              'offer them again.',
        'This cannot be undone.',
      ].join('\n\n'),
      ok: 'Delete',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => busy = true);
    final failed = <String>[];
    for (final j in sel) {
      final r = await st.deleteJobChecked(car.id, j.id);
      if (!r.ok) failed.add('${j.title}: ${r.message}');
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      picked.clear();
    });
    snack(
      context,
      failed.isEmpty
          ? 'Deleted ${sel.length} job${sel.length == 1 ? '' : 's'}.'
          : '${sel.length - failed.length} deleted. Not deleted: '
                '${failed.join('; ')}',
    );
  }
}

/// Which of [sel] everything merges into (v0.29.5): the owner picks any
/// of them. A job with costs, parts or Excel source is suggested.
Future<Job?> pickJobToKeep(BuildContext context, List<Job> sel) {
  final suggested = sel.firstWhere(
    (j) => !isThinJob(j),
    orElse: () => sel.first,
  );
  var pick = suggested;
  return showDialog<Job>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, set) => AlertDialog(
        title: const Text('Merge everything into which job?'),
        content: SingleChildScrollView(
          child: RadioGroup<String>(
            groupValue: pick.id,
            onChanged: (v) =>
                set(() => pick = sel.firstWhere((j) => j.id == v)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final j in sel)
                  RadioListTile<String>(
                    contentPadding: EdgeInsets.zero,
                    value: j.id,
                    title: Text(j.title.isEmpty ? '(no title)' : j.title),
                    subtitle: Text(
                      [
                        j.tarih.isEmpty ? 'Date not known' : fmtD(j.tarih),
                        if (j.lines.isNotEmpty) '${j.lines.length} lines',
                        if (j.parts.isNotEmpty) 'parts',
                        if (isExcelJob(j)) 'Excel',
                        if (identical(j, suggested) && !isThinJob(j))
                          'suggested',
                      ].join(' · '),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, pick),
            child: const Text('Next'),
          ),
        ],
      ),
    ),
  );
}

class _LineCtl {
  final item = TextEditingController();
  final amount = TextEditingController();
  String pb = 'TL';
  List<String> costIds = [];
  Map<String, double> shares = {};
  _LineCtl([JobLine? l]) {
    if (l == null) return;
    item.text = l.item;
    amount.text = l.tutar == null ? '' : amountText(l.tutar, '');
    pb = l.pb;
    costIds = [...l.costIds];
    shares = {...l.shares};
  }

  Map<String, dynamic> toMap() => {
    'item': item.text,
    'tutar': parseAmt(amount.text).v,
    'pb': pb,
    'costIds': costIds,
    'shares': shares,
  };

  void dispose() {
    item.dispose();
    amount.dispose();
  }
}

class JobEditor extends StatefulWidget {
  final Car car;
  final Job? job;

  /// Spares to record as fitted by this work, opened from a part's own
  /// page (owner 2026-12-20): they are added to "Parts fitted and taken
  /// off" and fitted when the record is saved.
  final List<Item> fit;
  const JobEditor({
    super.key,
    required this.car,
    this.job,
    this.fit = const [],
  });
  @override
  State<JobEditor> createState() => _JobEditorState();
}

class _JobEditorState extends State<JobEditor> {
  late final j = widget.job;
  late final title = TextEditingController(
    text:
        j?.title ??
        (widget.fit.isEmpty ? null : 'Fitted ${widget.fit.first.name}'),
  );
  late final note = TextEditingController(text: j?.note);
  late String date = j?.tarih ?? todayStr();
  late CostType type = j?.type ?? CostType.maintenance;
  late final km = TextEditingController(text: j?.km?.toString() ?? '');
  late List<String> maint = [...?j?.maint];
  late List<String> photos = [...?j?.photos];
  late final lines = [
    for (final l in j?.lines ?? const <JobLine>[])
      if (l.part.isEmpty) _LineCtl(l),
  ];

  /// Stage 3: parts fitted and removed (as stored), and the lines that
  /// carry fitted pieces' purchase shares (kept as they are; the save
  /// brings them in step with the parts).
  late var parts = [
    for (final p in j?.parts ?? const <JobPart>[]) p.toMap(),
    for (final (k, i) in [
      for (final i in widget.fit)
        if (!(j?.parts ?? const <JobPart>[]).any((p) => p.item == i.id)) i,
    ].indexed)
      {'e': _freshKey(k), 'act': 'fitted', 'item': i.id},
  ];

  /// The k-th new part key after the record's own ones.
  String _freshKey(int k) {
    final used = {for (final p in j?.parts ?? const <JobPart>[]) p.e};
    var n = 1;
    for (var x = 0; ; n++) {
      if (used.contains('p$n')) continue;
      if (x == k) break;
      x++;
    }
    return 'p$n';
  }

  late final partLines = [
    for (final l in j?.lines ?? const <JobLine>[])
      if (l.part.isNotEmpty) l.toMap(),
  ];

  /// Part of a cost taken from another Work done record, moved on save:
  /// donor job id -> cost id -> amount (in the cost's currency).
  final takes = <String, Map<String, double>>{};

  Future<void> _save() async {
    if (title.text.trim().isEmpty) {
      return snack(context, 'Give the job a title.');
    }
    final out = <Map<String, dynamic>>[];
    final byId = {for (final c in _costs(StoreScope.of(context))) c.id: c};
    for (final l in lines) {
      // A line with no name used to be dropped here with its linked
      // costs: it now takes the costs' name instead.
      final name =
          lineNameFor(l.item.text, [
            for (final id in l.costIds) byId[id]?.item ?? '',
          ]) ??
          (l.costIds.isEmpty ? null : 'Linked costs');
      if (name == null) {
        if (l.amount.text.trim().isEmpty) continue;
        return snack(
          context,
          'A row has an amount but no name. Tap it and name it.',
        );
      }
      final a = parseAmt(l.amount.text);
      if (a.err) return snack(context, 'Check the amount of "$name".');
      out.add(
        JobLine({
          'item': name,
          'tutar': a.v,
          'pb': l.pb,
          'costIds': l.costIds,
          'shares': l.shares,
        }).toMap(),
      );
    }
    out.addAll(partLines);
    // Money needs an exact day (DEF-02); a date known only to the month or
    // year is fine for work with no amounts of its own.
    if (precisionOf(date) != DatePrecision.day &&
        out.any((l) => l['tutar'] != null && (l['costIds'] as List).isEmpty)) {
      return snack(
        context,
        'An amount typed here needs an exact day. Pick the day this was '
        'done, or add the payment from Costs instead.',
      );
    }
    final k = int.tryParse(km.text.replaceAll(RegExp(r'[.,\s]'), ''));
    final st = StoreScope.of(context);
    final r = await st.saveJobAllocated(
      widget.car.id,
      carryOver(j?.data, {
        'tarih': date,
        'title': title.text,
        'type': type.key,
        'lines': out,
        'parts': parts,
        'maint': maint,
        'photos': photos,
        'km': k,
        'note': note.text,
        'src': j?.src,
        'ord': j?.ord ?? DateTime.now().millisecondsSinceEpoch,
        // Put under a wishlist job while this editor was open.
        'wish': st
            .jobsOf(widget.car.id)
            .where((x) => x.id == j?.id)
            .firstOrNull
            ?.data['wish'],
      }),
      id: j?.id,
      takeFrom: takes,
    );
    if (!mounted) return;
    if (!r.ok) {
      // Refused (e.g. a cost already shared out to another Work done):
      // say so plainly; the editor stays open with everything kept.
      await showDialog<void>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Not saved'),
          content: Text(r.message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }
    if (!linkSaved(context, r)) return;
    // Logged without amounts (costs are never logged).
    for (final d in takes.entries) {
      final donor = st.jobsOf(widget.car.id).where((x) => x.id == d.key);
      for (final cid in d.value.keys) {
        final c = _costs(st).where((c) => c.id == cid).firstOrNull;
        st.logChange(
          widget.car.id,
          'Part of “${c?.item ?? 'a cost'}” moved from '
          '${donor.firstOrNull?.title ?? 'another Work done'} to '
          '${title.text.trim()}',
          group: 'Jobs',
        );
      }
    }
    if (j == null) {
      st.logChange(
        widget.car.id,
        'Work done: ${title.text.trim()}',
        group: 'Jobs',
      );
    } else if (j!.tarih != date || j!.km != k) {
      // Corrections move the due dates of the linked plan items.
      st.logChange(
        widget.car.id,
        'Work done corrected: ${title.text.trim()} '
        '(${[if (j!.tarih != date) '${j!.tarih} → $date', if (j!.km != k) 'km ${j!.km ?? '–'} → ${k ?? '–'}'].join(', ')})',
        group: 'Jobs',
      );
    }
    Navigator.pop(context);
  }

  /// The car's ledger plus the garage costs (Stage 3: a fitted piece of a
  /// garage-cost part carries its share under an '@garage:' id).
  List<Cost> _costs(Store st) => [
    ...st.costsOf(widget.car.id),
    ...garageCostsAsCosts(st.gcosts),
  ];

  /// What other Work done records take of [c] (this job left out).
  double _takenElsewhere(Store st, Cost c, {bool picking = false}) {
    final whole = (c.tutar ?? 0).toDouble();
    var t = 0.0;
    for (final (_, v) in usesOf(
      c.id,
      whole,
      st.jobsOf(widget.car.id),
      exceptJob: j?.id ?? '',
    )) {
      t += v;
    }
    // Paid ahead for planned work: held by the wishlist item until it is
    // recorded as done (owner 2026-12-19).
    for (final (_, v) in wishUsesOf(c.id, whole, st.wishOf(widget.car.id))) {
      t += v;
    }
    // Other lines of this same job.
    for (final o in lines) {
      if (o.costIds.contains(c.id)) t += o.shares[c.id] ?? whole;
    }
    // What this record is taking over from others on save (only while a
    // line still links the cost; the save drops other takes).
    if (picking || lines.any((o) => o.costIds.contains(c.id))) {
      for (final d in takes.values) {
        t -= d[c.id] ?? 0;
      }
    }
    return t;
  }

  // ---------------- Stage 3: parts fitted and removed ----------------

  String _slotName(Store st, String slot) =>
      st.buildOf(widget.car.id).where((b) => b.id == slot).firstOrNull?.name ??
      '';

  /// The rows of the fitted parts: row key -> their places in [parts].
  /// Pieces of the same part are one row.
  Map<String, List<int>> _partRows(Store st) {
    final out = <String, List<int>>{};
    for (final (k, m) in parts.indexed) {
      final p = JobPart(m);
      if (!p.fitted) continue;
      final i = st.item(p.item);
      (out[i == null ? 'e:${p.e}' : itemGroupKey(i)] ??= []).add(k);
    }
    return out;
  }

  List<Item> _itemsOf(Store st, List<int> row) => [
    for (final k in row) ?st.item(JobPart(parts[k]).item),
  ];

  /// The purchases of the parts of [row], as this car's cost ids.
  Set<String> _buysOf(Store st, List<int> row) => {
    for (final i in _itemsOf(st, row))
      if (partCostId(i, widget.car.id) case final id when id.isNotEmpty) id,
  };

  /// Every money line as the save writes it: the hand-made ones and one
  /// for each fitted piece that brings its purchase share.
  List<Map<String, dynamic>> _allLines(Store st) {
    final car = widget.car.id;
    final costs = costsById(st, car);
    double whole(String cid) => (costs[cid]?.tutar ?? 0).toDouble();
    return (withPartLines(
              {
                'parts': parts,
                'lines': [...partLines, for (final l in lines) l.toMap()],
              },
              car: car,
              jobId: j?.id ?? '',
              items: {for (final i in st.items) i.id: i},
              whole: whole,
              takenElsewhere: (cid) => cid.startsWith('@')
                  ? 0
                  : usesOf(
                      cid,
                      whole(cid),
                      st.jobsOf(car),
                      exceptJob: j?.id ?? '',
                    ).fold(0.0, (a, u) => a + u.$2),
            )['lines']
            as List)
        .cast<Map<String, dynamic>>();
  }

  /// "Parts and costs" (owner 2026-12-24): one list and one Add for what
  /// this work used. A part and its purchase are one row.
  List<Widget> _usesSection(BuildContext context, Store st) {
    final rows = _partRows(st);
    final all = _allLines(st);
    final byPart = {
      for (final m in all)
        if ('${m['part'] ?? ''}'.isNotEmpty) '${m['part']}': m,
    };
    final paidBy = linesOfParts(
      [for (final l in lines) l.costIds],
      {for (final e in rows.entries) e.key: _buysOf(st, e.value)},
    );
    final (t, left) = jobSum(
      Job(j?.id ?? '', {'tarih': date, 'lines': all}),
      widget.car,
      _costs(st),
      st.money,
    );
    final off = [
      for (final (k, m) in parts.indexed)
        if (!JobPart(m).fitted) (k, JobPart(m)),
    ];
    return [
      UsesCard(
        onAdd: () => _addUses(context, st),
        empty:
            'Nothing here yet. Tap Add for anything this job used: a part, '
            'labour, paint, a service.',
        totalLabel: 'Total',
        total: rows.isEmpty && lines.isEmpty
            ? null
            : cm(t, widget.car.currency),
        left: left,
        rows: [
          for (final e in rows.entries)
            _partTile(context, st, e.key, e.value, byPart, [
              for (final x in paidBy.entries)
                if (x.value == e.key) lines[x.key],
            ]),
          for (final (k, l) in lines.indexed)
            if (!paidBy.containsKey(k)) _lineTile(context, st, l),
          // Shelf uses recorded on this Work done (v0.24.4), read only.
          if (j != null)
            for (final x in st.shelf)
              for (final u in x.uses)
                if (u.job == j!.id && u.car == widget.car.id)
                  UseTile(name: x.name, sub: ['From the shelf', u.note]),
        ],
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          key: const ValueKey('uses-taken-off'),
          onPressed: () => _addRemoved(context, st),
          child: const Text(
            'Record an old part taken off',
            style: TextStyle(color: PL.blue),
          ),
        ),
      ),
      for (final (k, p) in off)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.output, size: 20),
          title: Text(_partTitle(st, p)),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                children: [
                  for (final f in removedFates.entries)
                    ChoiceChip(
                      label: Text(f.value),
                      selected: (p.fate.isEmpty ? 'spare' : p.fate) == f.key,
                      onSelected: (_) => setState(
                        () => parts[k] = {...parts[k], 'fate': f.key},
                      ),
                    ),
                ],
              ),
              ..._partsOnRemoved(st, k, p),
            ],
          ),
          trailing: IconButton(
            tooltip: 'Remove from this record',
            icon: const Icon(Icons.close),
            onPressed: () => setState(() => parts = [...parts]..removeAt(k)),
          ),
        ),
    ];
  }

  /// Why the parts of [row] bring no money of their own, or ''.
  String _whyNoMoney(Store st, List<int> row) {
    final buys = _buysOf(st, row);
    final l = lines.where((l) => l.costIds.any(buys.contains)).firstOrNull;
    if (l != null) return 'paid in “${l.item.text.trim()}”, counted once';
    final items = _itemsOf(st, row);
    if (items.isEmpty) return 'no cost recorded';
    final costs = costsById(st, widget.car.id);
    return whyNoMoney(
      moneyOf(
        items,
        all: st.items,
        car: widget.car.id,
        whole: (cid) => (costs[cid]?.tutar ?? 0).toDouble(),
        jobs: st.jobsOf(widget.car.id),
        jobId: j?.id ?? '',
      ),
    );
  }

  Widget _partTile(
    BuildContext context,
    Store st,
    String key,
    List<int> row,
    Map<String, Map<String, dynamic>> byPart,
    List<_LineCtl> paid,
  ) {
    final items = _itemsOf(st, row);
    final p = JobPart(parts[row.first]);
    final money = [
      for (final l in paid) l.toMap(),
      if (paid.isEmpty)
        for (final k in row) ?byPart['${parts[k]['e']}'],
    ];
    final on = [for (final i in items) ...partsOn(i.id, st.items)];
    final where = _whereOf(st, p);
    final name = items.isNotEmpty
        ? groupName(items)
        : p.item.isNotEmpty
        ? '(part removed from inventory)'
        : p.note.isNotEmpty
        ? p.note
        : _slotName(st, p.slot);
    return UseTile(
      key: ValueKey('use-$key'),
      name: name,
      sub: [
        'Fitted',
        if (row.length > 1) '${row.length} pieces',
        if (where != name) where,
        if (money.isEmpty) _whyNoMoney(st, row),
        if (on.isNotEmpty)
          'with ${on.length} part(s) on it: ${on.map((x) => x.name).join(', ')}',
      ],
      money: usesMoney(st, widget.car, money),
      onTap: () => _partSheet(context, st, key, name, paid),
    );
  }

  /// A part row's sheet: how many pieces, its money, where it sits.
  Future<void> _partSheet(
    BuildContext context,
    Store st,
    String key,
    String name,
    List<_LineCtl> paid,
  ) {
    final car = widget.car.id;
    final stored = {for (final p in j?.parts ?? const <JobPart>[]) p.item};
    // One more or one fewer piece: each then brings its own share.
    void setN(int n) {
      final row = _partRows(st)[key] ?? const [];
      if (row.isEmpty) return;
      final first = _itemsOf(st, row).first;
      if (n < row.length) {
        final out = [
          ...row
              .where((k) => !stored.contains('${parts[k]['item']}'))
              .toList()
              .reversed,
          ...row
              .where((k) => stored.contains('${parts[k]['item']}'))
              .toList()
              .reversed,
        ].take(row.length - n).toSet();
        parts = [
          for (final (k, m) in parts.indexed)
            if (!out.contains(k)) m,
        ];
      } else {
        for (final i in _spareOf(st, first, stored).take(n - row.length)) {
          parts = [...parts, _fitted(i, parts[row.first]['loc'])];
        }
      }
      lines.removeWhere(paid.contains);
      paid.clear();
      _dropUnusedTakes();
    }

    return useSheet(
      context,
      onRemove: () => setState(() {
        final out = (_partRows(st)[key] ?? const <int>[]).toSet();
        parts = [
          for (final (k, m) in parts.indexed)
            if (!out.contains(k)) m,
        ];
        lines.removeWhere(paid.contains);
        _dropUnusedTakes();
      }),
      body: (s, set) {
        final row = _partRows(st)[key] ?? const <int>[];
        final items = _itemsOf(st, row);
        final costs = costsById(st, car);
        final all = _allLines(st);
        final keys = {for (final k in row) '${parts[k]['e']}'};
        final money = [
          for (final l in paid) l.toMap(),
          if (paid.isEmpty)
            for (final m in all)
              if (keys.contains(m['part'])) m,
        ];
        final buys = _buysOf(st, row);
        final buy = buys.length == 1 ? costs[buys.single] : null;
        final whole = (buy?.tutar ?? 0).toDouble();
        final here = buy == null
            ? 0.0
            : jobShare({'lines': all}, buy.id, whole);
        final others = buy == null || buy.id.startsWith('@')
            ? 0.0
            : usesOf(
                buy.id,
                whole,
                st.jobsOf(car),
                exceptJob: j?.id ?? '',
              ).fold(0.0, (a, u) => a + u.$2);
        final why = money.isEmpty ? _whyNoMoney(st, row) : '';
        final pool = items.isEmpty
            ? 1
            : row.length + _spareOf(st, items.first, stored).length;
        final p = row.isEmpty ? null : JobPart(parts[row.first]);
        final where = p == null ? '' : _whereOf(st, p);
        return [
          ...useSheetHead(
            name,
            buy == null
                ? 'No purchase recorded for this car'
                : 'Bought ${fmtD(buy.tarih)} for ${amt(buy.tutar, buy.pb)}',
          ),
          if (pool > 1)
            PiecesStepper(
              n: row.length,
              of: pool,
              onChanged: (n) {
                setState(() => setN(n));
                set(() {});
              },
            ),
          CountedPanel([
            ('Counted in this job', usesMoney(st, widget.car, money)),
            if (why.isNotEmpty) (why[0].toUpperCase() + why.substring(1), ''),
            if (buy != null && why.isEmpty)
              (
                'Left for other jobs',
                amt(leftOf(whole, others + here), buy.pb),
              ),
          ]),
          if (items.isEmpty || items.first.loc.isEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('use-where'),
                icon: const Icon(Icons.place_outlined, size: 20),
                label: Text(where.isEmpty ? 'Where on the car?' : where),
                onPressed: () async {
                  final l = await pickLocation(
                    s,
                    name: name,
                    initial: p?.loc ?? const {},
                  );
                  if (l == null || !mounted) return;
                  setState(() {
                    for (final k in _partRows(st)[key] ?? const <int>[]) {
                      parts[k] = {...parts[k], 'loc': l}
                        ..removeWhere((x, _) => x == 'loc' && l.isEmpty);
                    }
                  });
                  if (s.mounted) set(() {});
                },
              ),
            ),
        ];
      },
    );
  }

  /// Other pieces of the same part that could be added to its row: spares,
  /// and those already on the car when the row holds such pieces.
  List<Item> _spareOf(Store st, Item like, Set<String> stored) => [
    for (final i in sameParts(
      like,
      st.items,
      car: widget.car.id,
      states: {
        ...itemStockStates,
        if (like.fitted && !stored.contains(like.id)) 'Fitted',
      },
      taken: {for (final p in parts) '${p['item'] ?? ''}'},
    ))
      if (!i.fitted || i.carId == widget.car.id) i,
  ];

  Map<String, dynamic> _fitted(Item i, [Object? loc]) => {
    'e': nextPartKey([for (final p in parts) JobPart(p)]),
    'act': 'fitted',
    'item': i.id,
    if (loc != null && i.loc.isEmpty) 'loc': loc,
  };

  Widget _lineTile(BuildContext context, Store st, _LineCtl l) {
    final byId = costsById(st, widget.car.id);
    final costs = [for (final id in l.costIds) byId[id]];
    final shared = costs.length == 1 && l.shares[l.costIds.single] != null;
    final name =
        lineNameFor(l.item.text, [for (final c in costs) c?.item ?? '']) ??
        '(no name yet)';
    return UseTile(
      name: name,
      sub: [
        if (l.costIds.isEmpty)
          l.amount.text.trim().isEmpty ? 'No amount' : 'Paid, typed here'
        else ...[
          'Paid',
          if (costs.any((c) => c == null)) '(cost removed)',
          if (costs.length > 1)
            '${costs.length} payments'
          else if (costs.single case final c?) ...[
            fmtD(c.tarih),
            if (shared) 'part of ${amt(c.tutar, c.pb)}',
          ],
        ],
      ],
      money: usesMoney(st, widget.car, [l.toMap()]),
      onTap: () => _lineSheet(context, st, l),
    );
  }

  /// A payment's or typed row's sheet.
  Future<void> _lineSheet(BuildContext context, Store st, _LineCtl l) =>
      useSheet(
        context,
        onRemove: () => setState(() {
          lines.remove(l);
          _dropUnusedTakes();
        }),
        body: (s, set) {
          void both(VoidCallback f) {
            setState(f);
            if (s.mounted) set(() {});
          }

          return [
            TextField(
              key: const ValueKey('use-name'),
              controller: l.item,
              decoration: const InputDecoration(labelText: 'Part or work'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 14),
            if (l.costIds.isEmpty) ...[
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('use-amount'),
                      controller: l.amount,
                      keyboardType: decimalKb,
                      decoration: const InputDecoration(labelText: 'Amount'),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  DropdownButton<String>(
                    value: l.pb,
                    items: [
                      for (final p in currencies)
                        DropdownMenuItem(value: p, child: Text(p)),
                    ],
                    onChanged: (v) => both(() => l.pb = v!),
                  ),
                ],
              ),
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Counts in the car\'s costs on the day of this work.',
                  style: TextStyle(color: PL.muted, fontSize: 13),
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () async {
                    await _recordAsCost(s, st, l);
                    if (s.mounted) set(() {});
                  },
                  child: const Text('Save it in Costs too'),
                ),
              ),
            ] else
              LineCosts(
                line: JobLine(l.toMap()),
                costs: costsById(st, widget.car.id),
                onShare: (c) async {
                  await _editShare(s, st, l, c);
                  if (s.mounted) set(() {});
                },
                onRemove: (id) => both(() {
                  l.costIds = [...l.costIds]..remove(id);
                  l.shares.remove(id);
                  _dropUnusedTakes();
                }),
              ),
          ];
        },
      );

  /// Amounts being taken over from other records go with their payment.
  void _dropUnusedTakes() {
    final used = {for (final o in lines) ...o.costIds};
    for (final d in takes.values) {
      d.removeWhere((k, _) => !used.contains(k));
    }
    takes.removeWhere((_, d) => d.isEmpty);
  }

  Future<void> _addUses(BuildContext context, Store st) async {
    final car = widget.car;
    final got = await openPage<PickedUses>(
      context,
      UsesPicker(
        car: car,
        title: title.text,
        wish: false,
        jobId: j?.id ?? '',
        date: precisionOf(date) == DatePrecision.day ? date : '',
        takenItems: {for (final p in parts) '${p['item'] ?? ''}'},
        takenCosts: {for (final l in lines) ...l.costIds},
        partCosts: {for (final r in _partRows(st).values) ..._buysOf(st, r)},
        left: (c) => leftOf(
          (c.tutar ?? 0).toDouble(),
          _takenElsewhere(st, c, picking: true),
        ),
        take: (ctx, c) => _takeShare(ctx, st, c),
        usedBy: (c) => [
          for (final (job, _) in usesOf(
            c.id,
            (c.tutar ?? 0).toDouble(),
            st.jobsOf(car.id),
            exceptJob: j?.id ?? '',
          ))
            job.title,
          for (final (w, _) in wishUsesOf(
            c.id,
            (c.tutar ?? 0).toDouble(),
            st.wishOf(car.id),
          ))
            'wishlist: ${w.title}',
        ],
      ),
    );
    if (!mounted) return;
    if (got == null) return setState(_dropUnusedTakes);
    setState(() {
      for (final g in got.parts) {
        for (final i in g) {
          parts = [...parts, _fitted(i)];
        }
      }
      for (final c in got.costs) {
        final whole = (c.tutar ?? 0).toDouble();
        final left = leftOf(whole, _takenElsewhere(st, c, picking: true));
        lines.add(
          _LineCtl(
            JobLine({
              'item': c.item,
              'pb': c.pb,
              'costIds': [c.id],
              // Partly used elsewhere: what is left, not the whole.
              if (cents(left) < cents(whole)) 'shares': {c.id: left},
            }),
          ),
        );
      }
      _dropUnusedTakes();
    });
    final f = got.fresh;
    if (f == null) return;
    if (!f.part) {
      setState(
        () => lines.add(
          _LineCtl(JobLine({'item': f.name, 'tutar': f.amount, 'pb': f.pb})),
        ),
      );
      return;
    }
    var id = '';
    if (f.amount != null) {
      // Bought for this work: the purchase and the part are recorded, so
      // the part brings its money like any other.
      if (!context.mounted) return;
      final r = await saveNewPurchase(
        context,
        st,
        car,
        f,
        type: type,
        usedOn: precisionOf(date) == DatePrecision.day ? date : '',
      );
      if (r == null || !mounted) return;
      id = r.$2;
    }
    setState(
      () => parts = [
        ...parts,
        {
          'e': nextPartKey([for (final p in parts) JobPart(p)]),
          'act': 'fitted',
          // With no purchase its record is made on save.
          if (id.isEmpty) 'note': f.name else 'item': id,
        },
      ],
    );
  }

  /// A part taken off that has parts on it (an engine with its
  /// alternator, owner 2026-12-15): each leaves with it, unless marked
  /// kept, spare, sold or thrown away here on its own.
  List<Widget> _partsOnRemoved(Store st, int k, JobPart p) {
    if (p.item.isEmpty) return const [];
    final on = partsOn(p.item, st.items);
    if (on.isEmpty) return const [];
    final name = st.item(p.item)?.name ?? 'it';
    return [
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          'Parts on $name (${on.length}): they leave with it unless you '
          'pick otherwise',
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
        ),
      ),
      for (final x in on)
        Padding(
          key: ValueKey('on-${x.id}'),
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(x.name, style: const TextStyle(fontSize: 12)),
              Wrap(
                spacing: 6,
                children: [
                  for (final f in {
                    '': 'Stays on $name',
                    ...removedFates,
                  }.entries)
                    ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(f.value),
                      selected: (p.parts[x.id] ?? '') == f.key,
                      onSelected: (_) => setState(() {
                        final w = {...p.parts};
                        if (f.key.isEmpty) {
                          w.remove(x.id);
                        } else {
                          w[x.id] = f.key;
                        }
                        parts[k] = {...parts[k], 'with': w}
                          ..removeWhere((key, v) => key == 'with' && w.isEmpty);
                      }),
                    ),
                ],
              ),
            ],
          ),
        ),
    ];
  }

  String _partTitle(Store st, JobPart p) {
    final i = st.item(p.item);
    final name = i?.name.isNotEmpty == true
        ? i!.name
        : p.item.isEmpty
        ? (p.note.isNotEmpty ? p.note : _slotName(st, p.slot))
        : '(part removed from inventory)';
    final where = _whereOf(st, p);
    return [
      'Taken off: $name',
      if (where.isNotEmpty && where != name) where,
    ].join(' · ');
  }

  /// The location from the fixed list; older records show their build
  /// sheet position instead.
  String _whereOf(Store st, JobPart p) {
    final i = st.item(p.item);
    final l = locText(i?.loc.isNotEmpty == true ? i!.loc : p.loc);
    return l.isNotEmpty ? l : _slotName(st, p.slot);
  }

  /// Which wishlist job this Work done belongs under (owner 2026-12-21:
  /// "Door panel refurbishment" is a step of "Install or refurbish
  /// interior panels and trim"). It is a Done item inside that job, linked
  /// to this record, so the job's progress counts it.
  Widget _wishParentTile(BuildContext context, Store st, Job j) {
    final wishes = st.wishOf(widget.car.id);
    final mine = wishes.where((w) => w.job == j.id).firstOrNull;
    final parent = mine == null
        ? null
        : wishes.where((w) => w.id == mine.parent).firstOrNull;
    return ListTile(
      key: const ValueKey('job-wish-parent'),
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.account_tree_outlined),
      title: Text(
        parent == null
            ? 'Part of a larger job? Put it under a wishlist job…'
            : 'Part of: ${pathOf(parent, wishes)}',
      ),
      subtitle: Text(
        parent == null
            ? 'It shows there as a done step and counts in its progress'
            : 'Shown there as a done step. Tap to move it',
        style: const TextStyle(fontSize: 12),
      ),
      onTap: () async {
        final choices = parentChoices(mine, wishes);
        if (choices.isEmpty) {
          return snack(context, 'No wishlist jobs on this car yet.');
        }
        final p = await showDialog<WishItem>(
          context: context,
          builder: (d) => SimpleDialog(
            title: const Text('Under which wishlist job?'),
            children: [
              for (final w in choices)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(d, w),
                  child: Text(pathOf(w, wishes)),
                ),
            ],
          ),
        );
        if (p == null || !context.mounted) return;
        await st.putJobUnderWish(widget.car.id, j, p, mine: mine);
        if (context.mounted) setState(() {});
      },
    );
  }

  Future<void> _addRemoved(BuildContext context, Store st) async {
    // The parts on this car, by name (owner 2026-12-08: parts, not
    // positions); the last line adds an old part that has no record.
    // Parts fitted on this same Work done are the new ones, never what
    // came off.
    final fittedHere = {
      for (final p in parts)
        if (p['act'] == 'fitted') '${p['item'] ?? ''}',
    };
    final got = await pickPartOff(context, st, widget.car, exclude: fittedHere);
    if (got == null || !context.mounted) return;
    final picked = got is TakeOff ? got.item : null;
    final name = picked?.name ?? (got as AddNew).name;
    // Fitted after this Work done's day: it cannot have come off then (a
    // back-dated event never changes the current state). Fitted the same
    // day: most likely the new part.
    if (picked case final i?) {
      final f = fittedOn(i);
      final c = f.isEmpty ? -1 : periodStart(f).compareTo(periodStart(date));
      if (c > 0) {
        snack(
          context,
          '${i.name} was fitted on ${fmtD(f)}, after this Work done '
          '(${fmtD(date)}), so it cannot have come off then. If the old '
          'part has no record, use Add “…” at the bottom of the list.',
        );
        return;
      }
      if (c == 0 &&
          !await confirm(
            context,
            'Take off ${i.name}?',
            'It was fitted on ${fmtD(f)}, the same day as this Work done: '
                'it may be the new part. If the old part has no record of '
                'its own, cancel and use Add “…” at the bottom of the list.',
          )) {
        return;
      }
      if (!context.mounted) return;
    }
    // An old part with no record: where it was, optional.
    var loc = const <String, String>{};
    if (picked == null) {
      final l = await pickLocation(context, name: name);
      if (l == null || !context.mounted) return;
      loc = l;
    }
    final fate = await showDialog<String>(
      context: context,
      builder: (d) => SimpleDialog(
        title: Text('$name: what happens to it?'),
        children: [
          for (final f in removedFates.entries)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(d, f.key),
              child: Text(f.value),
            ),
        ],
      ),
    );
    if (fate == null) return;
    setState(() {
      parts = [
        ...parts,
        {
          'e': nextPartKey([for (final p in parts) JobPart(p)]),
          'act': 'removed',
          // Kept in step with the build sheet behind the scenes.
          if (picked != null && picked.slot.isNotEmpty) 'slot': picked.slot,
          if (picked == null) 'note': name,
          if (loc.isNotEmpty) 'loc': loc,
          'fate': fate,
          if (picked != null) 'item': picked.id,
        },
      ];
    });
  }

  /// A cost used in full by other Work done: move part of it here. The
  /// other record keeps the rest; nothing changes until this one is saved.
  Future<bool> _takeShare(BuildContext context, Store st, Cost c) async {
    final whole = (c.tutar ?? 0).toDouble();
    final users = [
      for (final (job, v) in usesOf(
        c.id,
        whole,
        st.jobsOf(widget.car.id),
        exceptJob: j?.id ?? '',
      ))
        (job, v - (takes[job.id]?[c.id] ?? 0)),
    ].where((u) => u.$2 > 0).toList();
    if (users.isEmpty) return false;
    var from = users.first.$1.id;
    final ctl = TextEditingController();
    final v = await showDialog<double>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) {
          final has = users.firstWhere((u) => u.$1.id == from).$2;
          return AlertDialog(
            title: Text('Take part of ${c.item}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${amt(c.tutar, c.pb)} on ${fmtD(c.tarih)} is used in '
                    'full. Take part of it from:',
                    style: const TextStyle(color: PL.muted),
                  ),
                  RadioGroup<String>(
                    groupValue: from,
                    onChanged: (x) => set(() => from = x!),
                    child: Column(
                      children: [
                        for (final (job, s) in users)
                          RadioListTile<String>(
                            contentPadding: EdgeInsets.zero,
                            value: job.id,
                            title: Text(
                              job.title.isEmpty ? '(untitled)' : job.title,
                            ),
                            subtitle: Text(
                              '${fmtD(job.tarih)} · uses ${amt(s, c.pb)}',
                            ),
                          ),
                      ],
                    ),
                  ),
                  TextField(
                    controller: ctl,
                    autofocus: true,
                    keyboardType: decimalKb,
                    decoration: InputDecoration(
                      labelText: 'Amount to take (${c.pb})',
                      helperText:
                          'Up to ${amt(has, c.pb)}. The other '
                          'record keeps the rest.',
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(d, has),
                child: const Text('Take all'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(d, parseAmt(ctl.text).v),
                child: const Text('Take'),
              ),
            ],
          );
        },
      ),
    );
    ctl.dispose();
    if (v == null || !context.mounted) return false;
    final has = users.firstWhere((u) => u.$1.id == from).$2;
    if (v <= 0 || !fits(has, 0, v)) {
      snack(context, 'Choose an amount above 0 and up to ${amt(has, c.pb)}.');
      return false;
    }
    setState(() {
      final m = takes[from] ??= {};
      m[c.id] = cents((m[c.id] ?? 0) + v);
    });
    return true;
  }

  Future<void> _editShare(
    BuildContext context,
    Store st,
    _LineCtl l,
    Cost c,
  ) async {
    final whole = (c.tutar ?? 0).toDouble();
    final mine = l.shares[c.id] ?? whole;
    final left = leftOf(whole, _takenElsewhere(st, c) - mine);
    final ctl = TextEditingController(text: amountText(mine, ''));
    final v = await showDialog<double>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Share of ${c.item}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${amt(c.tutar, c.pb)} on ${fmtD(c.tarih)}. Free for this '
              'job: ${amt(left, c.pb)}.',
              style: const TextStyle(color: PL.muted),
            ),
            TextField(
              controller: ctl,
              autofocus: true,
              keyboardType: decimalKb,
              decoration: InputDecoration(labelText: 'Amount (${c.pb})'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(d, whole),
            child: const Text('Whole cost'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, parseAmt(ctl.text).v),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    ctl.dispose();
    if (v == null || !context.mounted) return;
    if (v <= 0 || !fits(left, 0, v)) {
      return snack(
        context,
        'Choose an amount above 0 and up to ${amt(left, c.pb)}.',
      );
    }
    setState(() {
      if (cents(v) == cents(whole)) {
        l.shares.remove(c.id);
      } else {
        l.shares[c.id] = cents(v);
      }
    });
  }

  /// A line that is real spending not yet in the ledger: makes the ledger
  /// cost from the line (text, amount, currency, the job's date and type)
  /// through the normal cost save, then links the line to it.
  Future<void> _recordAsCost(BuildContext context, Store st, _LineCtl l) async {
    final a = parseAmt(l.amount.text);
    if (l.item.text.trim().isEmpty || a.err || a.v == null) {
      return snack(context, 'Give it a name and an amount first.');
    }
    if (precisionOf(date) != DatePrecision.day) {
      return snack(
        context,
        'A cost needs an exact day: pick the job\'s day first.',
      );
    }
    if (!await confirm(
      context,
      'Add this to the ledger?',
      '${l.item.text.trim()} · ${amt(a.v, l.pb)} on ${fmtD(date)}. It is '
          'saved as a cost now and linked to this job.',
    )) {
      return;
    }
    if (!context.mounted) return;
    final r = await st.saveCostChecked(widget.car.id, {
      'item': l.item.text.trim(),
      'tutar': a.v,
      'tutarF': a.f,
      'pb': l.pb,
      'tarih': date,
      'type': type.key,
    });
    if (!context.mounted || !linkSaved(context, r)) return;
    setState(() {
      l.costIds = [r.id];
      l.shares.clear();
      l.amount.clear();
    });
  }

  @override
  void dispose() {
    title.dispose();
    note.dispose();
    km.dispose();
    for (final x in lines) {
      x.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(j == null ? 'Add work done' : 'Work done'),
        actions: [
          if (j != null && isThinJob(j!))
            IconButton(
              tooltip: 'Merge into another job',
              icon: const Icon(Icons.call_merge),
              onPressed: () async {
                if (await pickAndMergeJob(context, widget.car, j!) &&
                    context.mounted) {
                  Navigator.pop(context);
                }
              },
            ),
          if (j != null)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirm(context, 'Delete this job?', j!.title)) {
                  return;
                }
                if (!context.mounted) return;
                // Stage 3: its part events are reversed, never deleted.
                final r = await st.deleteJobChecked(widget.car.id, j!.id);
                if (!context.mounted || !linkSaved(context, r)) return;
                Navigator.pop(context);
              },
            ),
          TextButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          tf(title, 'What was done', autofocus: j == null),
          Row(
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.event),
                label: Text(date.isEmpty ? 'Date not known' : fmtD(date)),
                onPressed: () async {
                  final p = await pickHistDate(context, date);
                  if (p != null) setState(() => date = p);
                },
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SegmentedButton<CostType>(
                  segments: const [
                    ButtonSegment(
                      value: CostType.maintenance,
                      label: Text('Maintenance'),
                    ),
                    ButtonSegment(
                      value: CostType.restoration,
                      label: Text('Restoration & Upgrade'),
                    ),
                  ],
                  selected: {type},
                  onSelectionChanged: (v) => setState(() => type = v.first),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          tf(km, 'Km at the time (optional)', kb: TextInputType.number),
          // First after the basics, as in the agreed design (2026-12-24).
          ..._usesSection(context, st),
          const SizedBox(height: 8),
          if (j != null) _wishParentTile(context, st, j!),
          JobPhotos(
            car: widget.car,
            ids: photos,
            caption: () => title.text,
            onChanged: (v) => setState(() => photos = v),
          ),
          SectionTitle(
            'Maintenance plan items done',
            trailing: TextButton.icon(
              icon: const Icon(Icons.add_link),
              label: const Text('Link'),
              onPressed: () async {
                final add = await _pickMaint(
                  context,
                  st.maintOf(widget.car.id),
                  maint,
                );
                if (add != null) setState(() => maint = [...maint, add]);
              },
            ),
          ),
          if (maint.isEmpty)
            const Text(
              'None linked. Linking an item records it as done on this '
              'date and km, and moves its next due date.',
              style: TextStyle(color: PL.muted, fontSize: 12),
            ),
          Wrap(
            spacing: 6,
            children: [
              for (final id in maint)
                InputChip(
                  label: Text(
                    st
                            .maintOf(widget.car.id)
                            .where((m) => m.id == id)
                            .firstOrNull
                            ?.item ??
                        '(removed item)',
                  ),
                  onDeleted: () =>
                      setState(() => maint = [...maint]..remove(id)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          tf(note, 'Note', lines: 4),
        ],
      ),
    );
  }
}

Future<String?> _pickMaint(
  BuildContext context,
  List<MaintItem> items,
  List<String> have,
) => showDialog<String>(
  context: context,
  builder: (d) => SimpleDialog(
    title: const Text('Which maintenance item?'),
    children: [
      for (final m in items.where((m) => !have.contains(m.id)))
        SimpleDialogOption(
          onPressed: () => Navigator.pop(d, m.id),
          child: Text([m.item, if (m.group.isNotEmpty) m.group].join(' · ')),
        ),
      if (items.isEmpty)
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('This car has no maintenance plan yet.'),
        ),
    ],
  ),
);
