// Work done on one car (the Yapılanlar sheet, and Work done records from the
// maintenance plan): what was done, when, at what km, which plan items it
// carried out, and what it cost, line by line. Lines can point at ledger
// costs. Records are called jobs in the code (Job).
import 'package:garage_money/garage_money.dart';
import 'package:material_ui/material_ui.dart';

import '../calc.dart';
import '../edit.dart';
import '../format.dart';
import '../hdate.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

/// A job's total in the car's currency: linked costs at their own dates,
/// other lines at the job's date.
double jobTotal(Job j, Car car, List<Cost> costs, Money m) {
  final byId = {for (final c in costs) c.id: c};
  var t = 0.0;
  for (final l in j.lines) {
    if (l.costIds.isNotEmpty) {
      for (final id in l.costIds) {
        final c = byId[id];
        final v = c == null ? null : valueOf(c, car, m);
        if (v != null) t += v.inCur(car.currency);
      }
    } else if (l.tutar != null && j.tarih.isNotEmpty) {
      t += m.convert(l.tutar!, l.pb, car.currency, j.tarih) ?? 0;
    }
  }
  return t;
}

class JobsTab extends StatelessWidget {
  final Car car;
  const JobsTab({super.key, required this.car});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final all = st.jobsOf(car.id);
    final costs = st.costsOf(car.id);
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
        return ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            for (final j in jobs)
              Card(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                child: InkWell(
                  onTap: () => openPage(context, JobEditor(car: car, job: j)),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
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
      },
    );
  }
}

class _LineCtl {
  final item = TextEditingController();
  final amount = TextEditingController();
  String pb = 'TL';
  List<String> costIds = [];
  _LineCtl([JobLine? l]) {
    if (l == null) return;
    item.text = l.item;
    amount.text = l.tutar == null ? '' : amountText(l.tutar, '');
    pb = l.pb;
    costIds = [...l.costIds];
  }

  void dispose() {
    item.dispose();
    amount.dispose();
  }
}

class JobEditor extends StatefulWidget {
  final Car car;
  final Job? job;
  const JobEditor({super.key, required this.car, this.job});
  @override
  State<JobEditor> createState() => _JobEditorState();
}

class _JobEditorState extends State<JobEditor> {
  late final j = widget.job;
  late final title = TextEditingController(text: j?.title);
  late final note = TextEditingController(text: j?.note);
  late String date = j?.tarih ?? todayStr();
  late CostType type = j?.type ?? CostType.maintenance;
  late final km = TextEditingController(text: j?.km?.toString() ?? '');
  late List<String> maint = [...?j?.maint];
  late final lines = [
    for (final l in j?.lines ?? const <JobLine>[]) _LineCtl(l),
    if (j == null) _LineCtl(),
  ];

  Future<void> _save() async {
    if (title.text.trim().isEmpty) {
      return snack(context, 'Give the job a title.');
    }
    final out = <Map<String, dynamic>>[];
    for (final l in lines) {
      if (l.item.text.trim().isEmpty) continue;
      final a = parseAmt(l.amount.text);
      if (a.err) return snack(context, 'Check the amount of "${l.item.text}".');
      out.add(
        JobLine({
          'item': l.item.text.trim(),
          'tutar': a.v,
          'pb': l.pb,
          'costIds': l.costIds,
        }).toMap(),
      );
    }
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
    final r = await st.saveJobChecked(
      widget.car.id,
      carryOver(j?.data, {
        'tarih': date,
        'title': title.text,
        'type': type.key,
        'lines': out,
        'maint': maint,
        'km': k,
        'note': note.text,
        'src': j?.src,
        'ord': j?.ord ?? DateTime.now().millisecondsSinceEpoch,
      }),
      id: j?.id,
    );
    if (!mounted || !linkSaved(context, r)) return;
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
          if (j != null)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirm(context, 'Delete this job?', j!.title)) {
                  return;
                }
                if (!context.mounted) return;
                st.deleteDoc(st.jobsRef(widget.car.id), j!.id);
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
              child: Row(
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
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: l.amount,
                      keyboardType: decimalKb,
                      decoration: const InputDecoration(labelText: 'Amount'),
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
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() => lines.remove(l)),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          tf(note, 'Note', lines: 4),
          const Text(
            'Lines linked to a ledger cost count that cost in the job total. '
            'The job does not add to the car\'s spending: the ledger does.',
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
