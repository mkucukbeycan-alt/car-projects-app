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
import '../job_parts.dart';
import '../models.dart';
import '../packages.dart' show parentChoices, pathOf;
import '../part_history.dart' show fittedOn, periodStart;
import '../store.dart';
import '../shelf.dart';
import '../theme.dart';
import '../widgets.dart';
import 'job_twins.dart';
import 'inventory.dart' show AddNew, TakeOff, pickPartGroupOrName, pickPartOff;
import '../location.dart' show locText;
import 'job_photos.dart';
import 'location_picker.dart';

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
    if (j == null) _LineCtl(),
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
          'A line has an amount but no name. Fill in "Part or work".',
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
        'Lines with an amount need an exact day. Pick a day, or link the '
        'lines to ledger costs.',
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

  /// Fitted and removed parts: optional; a Work done with neither saves.
  List<Widget> _partsSection(BuildContext context, Store st) {
    final ps = [for (final p in parts) JobPart(p)];
    return [
      SectionTitle(
        'Parts fitted and taken off',
        trailing: Wrap(
          children: [
            TextButton.icon(
              icon: const Icon(Icons.build_circle_outlined),
              label: const Text('Fitted'),
              onPressed: () => _addFitted(context, st),
            ),
            TextButton.icon(
              icon: const Icon(Icons.output),
              label: const Text('Taken off'),
              onPressed: () => _addRemoved(context, st),
            ),
          ],
        ),
      ),
      if (ps.isEmpty)
        const Text(
          'Optional. Fitting a part from the inventory records it on the '
          'car and puts its share of the purchase on this work.',
          style: TextStyle(color: PL.muted, fontSize: 12),
        ),
      // Shelf uses recorded on this Work done (v0.24.4), read only.
      if (j != null)
        for (final x in st.shelf)
          for (final u in x.uses)
            if (u.job == j!.id && u.car == widget.car.id)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.shelves, size: 20),
                title: Text('From the shelf: ${x.name}'),
                subtitle: u.note.isEmpty ? null : Text(u.note),
              ),
      for (final (k, p) in ps.indexed)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            p.fitted ? Icons.build_circle_outlined : Icons.output,
            size: 20,
          ),
          title: Text(_partTitle(st, p)),
          subtitle: p.fitted
              ? Text(
                  [
                    _partMoney(st, p),
                    if (partsOn(p.item, st.items) case final on
                        when p.item.isNotEmpty && on.isNotEmpty)
                      'with ${on.length} part(s) on it: '
                          '${on.map((x) => x.name).join(', ')}',
                  ].where((x) => x.isNotEmpty).join('\n'),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final f in removedFates.entries)
                          ChoiceChip(
                            label: Text(f.value),
                            selected:
                                (p.fate.isEmpty ? 'spare' : p.fate) == f.key,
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
    // The location from the fixed list; older records show their build
    // sheet position instead.
    final l = locText(i?.loc.isNotEmpty == true ? i!.loc : p.loc);
    final where = l.isNotEmpty ? l : _slotName(st, p.slot);
    return [
      '${p.fitted ? 'Fitted' : 'Taken off'}: $name',
      if (where.isNotEmpty && where != name) where,
    ].join(' · ');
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

  /// The hand-made line of this record that links cost [cid], if any.
  _LineCtl? _handLineOf(String cid) => cid.isEmpty
      ? null
      : lines.where((l) => l.costIds.contains(cid)).firstOrNull;

  /// Where a fitted piece's money stays (owner rules, proposal §2.6).
  String _partMoney(Store st, JobPart p) {
    final i = st.item(p.item);
    if (i == null) return p.item.isEmpty ? 'No purchase linked' : '';
    if (i.cost.isEmpty) return 'No purchase linked';
    if (i.alloc.isNotEmpty && i.alloc != j?.id) {
      return 'Refit: its share stays with the Work done that first fitted it';
    }
    // Already counted on another Work done (e.g. linked by hand)?
    final cid = partCostId(i, widget.car.id);
    // The same purchase linked by hand on this record: counted once, on
    // that line (owner 2026-12-21).
    if (_handLineOf(cid) case final l?) {
      return 'Paid for in the cost line “${l.item.text.trim()}” below, '
          'counted once';
    }
    final whole = (_costs(st).where((c) => c.id == cid).firstOrNull?.tutar ?? 0)
        .toDouble();
    final uses = cid.startsWith('@')
        ? const <(Job, double)>[]
        : usesOf(cid, whole, st.jobsOf(widget.car.id), exceptJob: j?.id ?? '');
    final taken = uses.fold(0.0, (a, u) => a + u.$2);
    if (!partLines.any((l) => l['part'] == p.e) &&
        uses.isNotEmpty &&
        !fits(whole, taken, pieceShare(i, st.items, whole))) {
      return 'Its purchase is already counted on “${uses.first.$1.title}”: '
          'no second share';
    }
    if (i.costCar == garageLedger) {
      return 'Its share moves from the garage costs to this car';
    }
    if (i.costCar != widget.car.id) {
      return 'Bought on ${st.car(i.costCar)?.title ?? 'another car'}: '
          'the money stays there';
    }
    return 'Its share of the purchase goes on this work';
  }

  Future<void> _addFitted(BuildContext context, Store st) async {
    final taken = {for (final p in parts) '${p['item'] ?? ''}'};
    final stock = [
      for (final i in st.items)
        if (i.inStock &&
            !taken.contains(i.id) &&
            (i.carId.isEmpty || i.carId == widget.car.id))
          i,
    ];
    // Parts already fitted to this car (owner 2026-12-24): the Work done
    // records that it fitted them; they stay where they are.
    final onCar = [
      for (final i in st.items)
        if (i.fitted && i.carId == widget.car.id && !taken.contains(i.id)) i,
    ];
    // Search first; the last line adds a part that is not there.
    final got = await pickPartGroupOrName(context, st, stock, onCar: onCar);
    if (got == null || !context.mounted) return;
    var n = 1;
    if (got is List<Item> && got.length > 1) {
      final c = await showDialog<int>(
        context: context,
        builder: (d) => SimpleDialog(
          title: Text('How many of ${got.length}?'),
          children: [
            for (var k = 1; k <= got.length && k <= 20; k++)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(d, k),
                child: Text('$k'),
              ),
          ],
        ),
      );
      if (c == null || !context.mounted) return;
      n = c;
    }
    // Parts first (owner 2026-12-08): no build position is asked. Only a
    // part with no location yet gets the optional location sheet.
    final first = got is List<Item> ? got.first : null;
    var loc = first?.loc ?? const <String, String>{};
    if (loc.isEmpty && !(first?.fitted ?? false)) {
      final l = await pickLocation(
        context,
        name: got is AddNew ? got.name : first!.name,
      );
      if (l == null || !context.mounted) return;
      loc = l;
    }
    setState(() {
      if (got is AddNew) {
        // A new part with no purchase: its record is made on save.
        parts = [
          ...parts,
          {
            'e': nextPartKey([for (final p in parts) JobPart(p)]),
            'act': 'fitted',
            'note': got.name,
            if (loc.isNotEmpty) 'loc': loc,
          },
        ];
        return;
      }
      for (final i in (got as List<Item>).take(n)) {
        parts = [
          ...parts,
          {
            'e': nextPartKey([for (final p in parts) JobPart(p)]),
            'act': 'fitted',
            'item': i.id,
            if (i.loc.isEmpty && loc.isNotEmpty) 'loc': loc,
          },
        ];
      }
    });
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

  Widget _lineMenu(BuildContext context, Store st, _LineCtl l) =>
      PopupMenuButton<String>(
        tooltip: 'Line',
        onSelected: (v) async {
          switch (v) {
            case 'link':
              await _pickCosts(context, st, l);
            case 'record':
              await _recordAsCost(context, st, l);
            case 'remove':
              setState(() => lines.remove(l));
          }
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'link', child: Text('Link expenses…')),
          if (l.costIds.isEmpty)
            const PopupMenuItem(
              value: 'record',
              child: Text('Record as a cost in the ledger'),
            ),
          const PopupMenuItem(value: 'remove', child: Text('Remove line')),
        ],
      );

  /// The ledger costs a line uses, each with its share; tap to share.
  List<Widget> _linkedCosts(BuildContext context, Store st, _LineCtl l) {
    if (l.costIds.isEmpty) return const [];
    final byId = {for (final c in _costs(st)) c.id: c};
    return [
      Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          for (final id in l.costIds)
            InputChip(
              avatar: const Icon(Icons.receipt_long, size: 16),
              label: Text(switch (byId[id]) {
                null => '(cost removed)',
                final c => [
                  c.item,
                  fmtD(c.tarih),
                  l.shares[id] == null
                      ? amt(c.tutar, c.pb)
                      : '${amt(l.shares[id], c.pb)} of ${amt(c.tutar, c.pb)}',
                ].join(' · '),
              }),
              onPressed: byId[id] == null
                  ? null
                  : () => _editShare(context, st, l, byId[id]!),
              onDeleted: () => setState(() {
                l.costIds = [...l.costIds]..remove(id);
                l.shares.remove(id);
              }),
            ),
        ],
      ),
    ];
  }

  /// The job's total from what is on screen (linked costs at their own
  /// dates; typed amounts at the job's date).
  List<Widget> _totalLine(Store st) {
    if (!lines.any((l) => l.costIds.isNotEmpty || l.amount.text.isNotEmpty) &&
        parts.isEmpty) {
      return const [];
    }
    final tmp = Job(j?.id ?? '', {
      'tarih': date,
      'lines': [
        ...(withPartLines(
                  {'parts': parts, 'lines': partLines},
                  car: widget.car.id,
                  jobId: j?.id ?? '',
                  items: {for (final i in st.items) i.id: i},
                  whole: (cid) =>
                      (_costs(st)
                                  .where((c) => c.id == cid)
                                  .firstOrNull
                                  ?.tutar ??
                              0)
                          .toDouble(),
                )['lines']
                as List)
            .cast<Map<String, dynamic>>(),
        for (final l in lines)
          {
            'item': l.item.text,
            'tutar': parseAmt(l.amount.text).v,
            'pb': l.pb,
            'costIds': l.costIds,
            'shares': l.shares,
          },
      ],
    });
    final t = jobTotal(tmp, widget.car, _costs(st), st.money);
    return [
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          'Total: ${cm(t, widget.car.currency)}',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    ];
  }

  Future<void> _pickCosts(BuildContext context, Store st, _LineCtl l) async {
    // The car's own ledger only; garage-cost pieces come in by fitting
    // the part (Fitted parts below), never by hand-linking.
    final all = [...st.costsOf(widget.car.id)]
      ..sort((a, b) => b.tarih.compareTo(a.tarih));
    final picked = await openPage<List<String>>(
      context,
      CostPicker(
        costs: all,
        chosen: l.costIds,
        left: (c) => leftOf(
          (c.tutar ?? 0).toDouble(),
          _takenElsewhere(st, c, picking: true),
        ),
        take: (ctx, c) => _takeShare(ctx, st, c),
        usedBy: (c) => [
          for (final (job, _) in usesOf(
            c.id,
            (c.tutar ?? 0).toDouble(),
            st.jobsOf(widget.car.id),
            exceptJob: j?.id ?? '',
          ))
            job.title,
          for (final (w, _) in wishUsesOf(
            c.id,
            (c.tutar ?? 0).toDouble(),
            st.wishOf(widget.car.id),
          ))
            'wishlist: ${w.title}',
        ],
      ),
    );
    if (picked == null) return;
    setState(() {
      l.costIds = picked;
      l.shares.removeWhere((k, _) => !picked.contains(k));
      // A take for a cost no line uses any more is dropped.
      final used = {for (final o in lines) ...o.costIds};
      for (final d in takes.values) {
        d.removeWhere((k, _) => !used.contains(k));
      }
      takes.removeWhere((_, d) => d.isEmpty);
      // A cost partly used elsewhere: take what is left, not the whole.
      for (final id in picked) {
        final c = all.where((c) => c.id == id).firstOrNull;
        if (c == null || l.shares.containsKey(id)) continue;
        final whole = (c.tutar ?? 0).toDouble();
        final others = _takenElsewhere(st, c) - whole; // minus this line
        if (others > 0) l.shares[id] = leftOf(whole, others);
      }
      if (l.item.text.trim().isEmpty) {
        l.item.text =
            lineNameFor('', [
              for (final id in picked)
                all.where((c) => c.id == id).firstOrNull?.item ?? '',
            ]) ??
            '';
      }
      l.amount.clear();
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
              'line: ${amt(left, c.pb)}.',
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
      return snack(context, 'Give the line a text and an amount first.');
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
          'saved as a cost now and linked to this line.',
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
          // Simple by default (owner 2026-12-08): Work done is a
          // Yapılanlar block. Parts fitted / taken off stay for records
          // that already have them, and behind Show everything.
          if (st.showAll || parts.isNotEmpty) ..._partsSection(context, st),
          SectionTitle(
            'Lines',
            trailing: TextButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Add line'),
              onPressed: () => setState(() => lines.add(_LineCtl())),
            ),
          ),
          for (final l in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: l.item,
                          decoration: InputDecoration(
                            labelText: 'Part or work',
                            suffixIcon: l.costIds.isEmpty
                                ? null
                                : const Tooltip(
                                    message: 'Linked to a cost in the ledger',
                                    child: Icon(Icons.link, size: 18),
                                  ),
                          ),
                        ),
                      ),
                      // A line linked to the ledger takes its amounts from
                      // there; an amount typed here would count twice.
                      if (l.costIds.isEmpty) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: l.amount,
                            keyboardType: decimalKb,
                            decoration: const InputDecoration(
                              labelText: 'Amount',
                            ),
                          ),
                        ),
                        DropdownButton<String>(
                          value: l.pb,
                          items: [
                            for (final p in currencies)
                              DropdownMenuItem(value: p, child: Text(p)),
                          ],
                          onChanged: (v) => setState(() => l.pb = v!),
                        ),
                      ],
                      _lineMenu(context, st, l),
                    ],
                  ),
                  ..._linkedCosts(context, st, l),
                ],
              ),
            ),
          ..._totalLine(st),
          const SizedBox(height: 8),
          tf(note, 'Note', lines: 4),
          const Text(
            'Link a line to expenses already in the ledger (⋮ › Link '
            'expenses): they count in this job\'s total at their own date '
            'and currency, and can be shared between jobs. An amount typed '
            'here without a link is added to the car\'s costs at the date '
            'of this work; money is always counted once.',
            style: TextStyle(color: PL.muted, fontSize: 12),
          ),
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

/// Picks ledger costs of the car for a Work done line: newest first, with
/// a search, and what is still free of each.
/// Picks ledger costs for a Work done or a wishlist item line.
class CostPicker extends StatefulWidget {
  final List<Cost> costs;
  final List<String> chosen;
  final double Function(Cost) left;

  /// For a cost used in full elsewhere: take part of it (true when taken).
  /// Null: a cost used in full cannot be picked.
  final Future<bool> Function(BuildContext, Cost)? take;

  /// Titles of the other Work done records that already use a cost.
  final List<String> Function(Cost) usedBy;
  const CostPicker({
    super.key,
    required this.costs,
    required this.chosen,
    required this.left,
    this.take,
    required this.usedBy,
  });
  @override
  State<CostPicker> createState() => CostPickerState();
}

class CostPickerState extends State<CostPicker> {
  late final sel = {...widget.chosen};
  String q = '';

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final c in widget.costs)
        if (matchesQuery(q, [c.item, c.note, c.tarih, c.project])) c,
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Link expenses'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, [
              for (final c in widget.costs)
                if (sel.contains(c.id)) c.id,
            ]),
            child: Text('Done (${sel.length})'),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search the ledger',
              ),
              onChanged: (v) => setState(() => q = v),
            ),
          ),
          Expanded(
            child: ListView(
              children: [
                for (final c in shown)
                  Builder(
                    builder: (context) {
                      final whole = (c.tutar ?? 0).toDouble();
                      final free = widget.left(c);
                      final mine = sel.contains(c.id);
                      final full = !mine && free <= 0 && whole > 0;
                      final users = widget.usedBy(c);
                      final by = users.isEmpty
                          ? 'other Work done'
                          : users.map((t) => '“$t”').join(', ');
                      return CheckboxListTile(
                        value: mine,
                        onChanged: full
                            ? widget.take == null
                                  ? null
                                  : (_) async {
                                      if (await widget.take!(context, c) &&
                                          mounted) {
                                        setState(() => sel.add(c.id));
                                      }
                                    }
                            : (v) => setState(
                                () => v! ? sel.add(c.id) : sel.remove(c.id),
                              ),
                        title: Text(c.item),
                        subtitle: Text(
                          [
                            fmtD(c.tarih),
                            amt(c.tutar, c.pb),
                            if (full)
                              widget.take == null
                                  ? 'used in full by $by'
                                  : 'used in full by $by · tap to take part'
                            else if (cents(free) < cents(whole))
                              '${amt(free, c.pb)} still free (rest used by $by)',
                          ].join(' · '),
                        ),
                      );
                    },
                  ),
                if (shown.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'No costs match.',
                      style: TextStyle(color: PL.muted),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
