// Jobs done on one car (the Yapılanlar sheet): what was done, when, and
// what it cost, line by line. Lines can point at ledger costs.
import 'package:garage_money/garage_money.dart';
import 'package:material_ui/material_ui.dart';

import '../calc.dart';
import '../edit.dart';
import '../format.dart';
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
        if (v != null) t += car.currency == 'EUR' ? v.eur : v.usd;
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
      hint: 'Search jobs and what was done',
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
                              fmtD(j.tarih),
                              style: const TextStyle(
                                color: PL.muted,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Pill(j.type.label, typeColor(j.type)),
                          ],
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
                    ? 'No jobs logged yet. Import a workbook with a Yapılanlar '
                          'sheet, or add one with the + button.'
                    : 'No jobs match.',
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
  late final lines = [
    for (final l in j?.lines ?? const <JobLine>[]) _LineCtl(l),
    if (j == null) _LineCtl(),
  ];

  void _save() {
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
    final st = StoreScope.of(context);
    if (j == null) {
      st.logChange(widget.car.id, 'Job: ${title.text.trim()}', group: 'Jobs');
    }
    st.saveDoc(
      st.jobsRef(widget.car.id),
      carryOver(j?.data, {
        'tarih': date,
        'title': title.text,
        'type': type.key,
        'lines': out,
        'note': note.text,
        'src': j?.src,
        'ord': j?.ord ?? DateTime.now().millisecondsSinceEpoch,
      }),
      id: j?.id,
    );
    Navigator.pop(context);
  }

  @override
  void dispose() {
    title.dispose();
    note.dispose();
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
        title: Text(j == null ? 'Add job' : 'Job'),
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
                label: Text(fmtD(date)),
                onPressed: () async {
                  final p = await pickDate(context, date);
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
