// The maintenance plan of one car (ADR-5): each policy item, its interval,
// the years it is planned for, when it was last done and when it is due
// next. Done = a Work done record linked to the item; logging one takes
// two taps.
import 'package:garage_money/garage_money.dart';
import 'package:material_ui/material_ui.dart';

import '../edit.dart' show carryOver;
import '../format.dart';
import '../models.dart';
import '../plan.dart';
import '../store.dart';
import '../sync.dart';
import '../theme.dart';
import '../widgets.dart';
import 'jobs.dart' show JobEditor;
import 'maint_review.dart';

Color dueColor(DueState s) => switch (s) {
  DueState.condition => PL.blue,
  DueState.overdue => PL.red,
  DueState.thisYear => PL.orange,
  DueState.soon => PL.yellow,
  DueState.ok => PL.green,
  DueState.unknown => PL.purple,
  DueState.none => PL.muted,
};

String dueText(Due d) {
  final parts = <String>[
    switch (d.state) {
      DueState.overdue when d.year != null => 'Overdue since ${d.year}',
      DueState.thisYear => 'Due ${d.year}',
      DueState.soon || DueState.ok => 'Next ${d.year ?? ''}',
      _ => d.state.label,
    },
    if (d.km != null) 'at ${nf(d.km)} km',
    if (d.plannedThisYear) 'planned this year',
  ];
  // Audit BC-01: the dated history stays the reference; undated services
  // are flagged, because the item may have been done more recently.
  if (d.undated > 0) {
    return '${parts.join(' ')} · uncertain: ${d.undated} service'
        '${d.undated == 1 ? '' : 's'} with no date';
  }
  return parts.join(' ');
}

String fmtDone(String d) => d.length == 4 ? d : fmtD(d);

/// Work done records linked to [m], from the car's jobs.
List<DoneEntry> historyOf(Store st, Car car, MaintItem m) =>
    doneHistory(m, st.jobsOf(car.id));

/// Asks the date (and km) a job was done; returns the stored entry. The
/// date is as exact as it is known: day, month, year or not known (audit
/// ARC-10). Today's km is filled in only for today's date.
Future<String?> askDone(BuildContext context, MaintItem m, Car car) async {
  final today = todayStr();
  var date = today;
  final km = TextEditingController(
    text: kmPrefill(date, today, car.km)?.toString() ?? '',
  );
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, set) => AlertDialog(
        title: Text('Done: ${m.item}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.event),
              label: Text(date.isEmpty ? 'Date not known' : fmtD(date)),
              onPressed: () async {
                final p = await pickHistDate(
                  d,
                  date,
                  title: 'When was it done?',
                );
                if (p == null) return;
                set(() {
                  // The car's km today says nothing about an earlier date.
                  if (km.text == '${car.km ?? ''}' && p != today) km.clear();
                  if (p == today && km.text.isEmpty && car.km != null) {
                    km.text = '${car.km}';
                  }
                  date = p;
                });
              },
            ),
            if (date.isEmpty)
              const Text(
                'Recorded without a date: no next due date is worked out '
                'from it.',
                style: TextStyle(color: PL.muted, fontSize: 12),
              ),
            TextField(
              controller: km,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Km at the time (optional)',
                suffixText: 'km',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  final k = int.tryParse(km.text.replaceAll(RegExp(r'[.,\s]'), ''));
  disposeAfterDialog([km]); // audit AUD-18-05
  if (ok != true) return null;
  return doneEntry(date, k);
}

/// Logs [m] as done: a Work done record linked to it (ADR-5), with the
/// date as precisely as it is known and the km when given.
Future<void> logDone(
  BuildContext context,
  Store st,
  Car car,
  MaintItem m,
) async {
  final e = await askDone(context, m, car);
  if (e == null) return;
  final date = e.split('|').first;
  final km = int.tryParse(e.contains('|') ? e.split('|')[1] : '');
  // Audit S2-M4: wait briefly for the save; never claim success for a
  // rejected write, and report a late rejection (see sync.dart).
  final ref = st.jobsRef(car.id).doc();
  final (state, err) = await settle(
    ref.set({
      'tarih': date,
      'title': m.item,
      'type': CostType.maintenance.key,
      'lines': const [],
      'maint': [m.id],
      'km': ?km,
      'src': 'app',
      'ord': DateTime.now().millisecondsSinceEpoch,
    }),
    onLateError: (x) => st.reportSyncError('Logging ${m.item}', x),
  );
  if (state == SyncState.failed) {
    st.reportSyncError('Logging ${m.item}', err!);
    if (context.mounted) snack(context, 'Not logged: $err');
    return;
  }
  // Keep the car's odometer up to date when a newer reading is given.
  if (km != null && date.isNotEmpty && (car.km == null || km > car.km!)) {
    st.saveCar({'km': km, 'kmTarih': date}, id: car.id);
  }
  st.logChange(
    car.id,
    'Work done: ${m.item} (${date.isEmpty ? 'date not known' : fmtDone(date)})',
    group: m.group.isEmpty ? 'Maintenance' : m.group,
  );
  if (context.mounted) {
    snack(
      context,
      state == SyncState.pending
          ? 'Logged on this device (syncs when online): ${m.item}'
          : 'Logged as Work done: ${m.item}',
    );
  }
}

class MaintTab extends StatelessWidget {
  final Car car;
  const MaintTab({super.key, required this.car});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final items = st.maintOf(car.id);
    final today = todayStr();
    final jobs = st.jobsOf(car.id);
    final every = [
      for (final m in items) dueOf(m, today, carKm: car.km, jobs: jobs),
    ];
    final review = reviewCount(st, car);
    int n(DueState s) => every.where((d) => d.state == s).length;
    const chips = {
      'Overdue': DueState.overdue,
      'Due this year': DueState.thisYear,
      'Due next year': DueState.soon,
      'Never logged': DueState.unknown,
    };
    return Searchable(
      hint: 'Search maintenance',
      chips: chips.keys.toList(),
      builder: (q, chip) {
        final dues = [
          for (final d in every)
            if ((chip.isEmpty || d.state == chips[chip]) &&
                matchesQuery(q, [d.item.item, d.item.group, d.item.note]))
              d,
        ];
        final groups = <String, List<Due>>{};
        for (final d in dues) {
          groups
              .putIfAbsent(
                d.item.group.isEmpty ? 'Other' : d.item.group,
                () => [],
              )
              .add(d);
        }
        return ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Wrap(
                spacing: 22,
                runSpacing: 10,
                children: [
                  Stat('${n(DueState.overdue)}', 'Overdue', color: PL.red),
                  Stat(
                    '${n(DueState.thisYear)}',
                    'Due this year',
                    color: PL.orange,
                  ),
                  Stat(
                    '${n(DueState.soon)}',
                    'Due next year',
                    color: PL.yellow,
                  ),
                  Stat(
                    '${n(DueState.unknown)}',
                    'Never logged',
                    color: PL.purple,
                  ),
                  Stat(
                    car.km == null ? '–' : nf(car.km),
                    car.kmTarih.isEmpty ? 'Km' : 'Km on ${fmtD(car.kmTarih)}',
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
              child: Wrap(
                spacing: 4,
                children: [
                  TextButton.icon(
                    icon: const Icon(Icons.grid_on),
                    label: const Text('Year grid'),
                    onPressed: () => openPage(context, MaintGridPage(car: car)),
                  ),
                  TextButton.icon(
                    icon: Icon(
                      Icons.rule,
                      color: review > 0 ? PL.yellow : null,
                    ),
                    label: Text('Review records ($review)'),
                    onPressed: () =>
                        openPage(context, MaintReviewPage(car: car)),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 0),
              child: Text(
                'Tap ✓ to record Work done. Tap an item to change its '
                'interval, planned years or history.',
                style: TextStyle(color: PL.muted, fontSize: 12),
              ),
            ),
            for (final g in groups.entries) ...[
              SectionTitle(g.key),
              for (final d in g.value) _MaintTile(car: car, due: d),
            ],
            if (items.isEmpty)
              const Empty(
                'No maintenance plan yet. Import a workbook with a Bakım_Planı '
                'sheet, or add jobs with the + button.',
              )
            else if (dues.isEmpty)
              const Empty('Nothing matches.'),
          ],
        );
      },
    );
  }
}

class _MaintTile extends StatelessWidget {
  final Car car;
  final Due due;
  const _MaintTile({required this.car, required this.due});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final m = due.item;
    final c = dueColor(due.state);
    return ListTile(
      onTap: () => openPage(context, MaintEditor(car: car, item: m)),
      leading: Container(width: 4, height: 36, color: c),
      minLeadingWidth: 4,
      title: Text(m.item),
      subtitle: Text(
        [
          if (m.condition)
            'Condition-based'
          else if (m.every.isNotEmpty)
            m.every,
          if (m.basis.isNotEmpty) m.basis,
          if (due.last.isNotEmpty) 'last ${fmtDone(due.last)}',
          dueText(due),
        ].join(' · '),
        style: TextStyle(fontSize: 12, color: c == PL.muted ? PL.muted : null),
      ),
      trailing: IconButton(
        tooltip: 'Log as done',
        icon: const Icon(Icons.check_circle_outline),
        onPressed: () => logDone(context, st, car, m),
      ),
    );
  }
}

class MaintEditor extends StatefulWidget {
  final Car car;
  final MaintItem? item;
  const MaintEditor({super.key, required this.car, this.item});
  @override
  State<MaintEditor> createState() => _MaintEditorState();
}

class _MaintEditorState extends State<MaintEditor> {
  late final m = widget.item;
  late final item = TextEditingController(text: m?.item);
  late final group = TextEditingController(text: m?.group);
  late final every = TextEditingController(text: m?.every);
  late final years = TextEditingController(text: m?.years?.toString() ?? '');
  late final km = TextEditingController(text: m?.km?.toString() ?? '');
  late final note = TextEditingController(text: m?.note);
  late List<String> done = [...?m?.done]; // legacy entries
  late String basis = m?.basis ?? '';
  late bool condition = m?.condition ?? false;
  late List<int> planned = [...?m?.planned];

  @override
  void initState() {
    super.initState();
    // Typing the interval fills years and km, as on the sheet.
    every.addListener(() {
      final (y, k) = parseInterval(every.text);
      if (y != null) years.text = '$y';
      if (k != null) km.text = '$k';
    });
  }

  void _save() {
    if (item.text.trim().isEmpty) return snack(context, 'Name the job.');
    final st = StoreScope.of(context);
    st.saveDoc(
      st.maintRef(widget.car.id),
      carryOver(m?.data, {
        'item': item.text,
        'group': group.text,
        'every': every.text,
        'years': int.tryParse(years.text.trim()),
        'km': int.tryParse(km.text.replaceAll(RegExp(r'[.,\s]'), '')),
        'done': done..sort(),
        'basis': basis,
        'condition': condition,
        'planned': planned..sort(),
        'note': note.text,
        'src': m?.src,
        'ord': m?.ord ?? DateTime.now().millisecondsSinceEpoch,
      }),
      id: m?.id,
    );
    Navigator.pop(context);
  }

  @override
  void dispose() {
    item.dispose();
    group.dispose();
    every.dispose();
    years.dispose();
    km.dispose();
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final groups = {for (final x in st.maintOf(widget.car.id)) x.group}
      ..remove('');
    return Scaffold(
      appBar: AppBar(
        title: Text(m == null ? 'Add maintenance item' : 'Maintenance item'),
        actions: [
          if (m != null)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirm(context, 'Delete this job?', m!.item)) {
                  return;
                }
                if (!context.mounted) return;
                st.deleteDoc(st.maintRef(widget.car.id), m!.id);
                Navigator.pop(context);
              },
            ),
          TextButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          tf(item, 'Job', autofocus: m == null),
          tf(group, 'Group', help: 'e.g. PERİYODİK BAKIM, FRENLER'),
          if (groups.isNotEmpty)
            Wrap(
              spacing: 6,
              children: [
                for (final g in groups)
                  ActionChip(
                    label: Text(g),
                    onPressed: () => setState(() => group.text = g),
                  ),
              ],
            ),
          const SizedBox(height: 12),
          tf(every, 'Interval as written', help: 'e.g. 2 Yılda 1 / 20.000 km'),
          Row(
            children: [
              Expanded(
                child: tf(years, 'Every … years', kb: TextInputType.number),
              ),
              const SizedBox(width: 12),
              Expanded(child: tf(km, 'Every … km', kb: TextInputType.number)),
            ],
          ),
          const SizedBox(height: 8),
          const Text('Interval set by', style: TextStyle(color: PL.muted)),
          const SizedBox(height: 6),
          ChoiceRow(
            ['Not said', ...maintBases],
            basis.isEmpty ? 'Not said' : basis,
            (v) => setState(() => basis = v == 'Not said' ? '' : v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Condition-based'),
            subtitle: const Text(
              'Done when needed (e.g. an oil top-up), not on a fixed '
              'interval. Never shown as due.',
            ),
            value: condition,
            onChanged: (v) => setState(() => condition = v),
          ),
          SectionTitle(
            'Planned years',
            trailing: TextButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Add year'),
              onPressed: () async {
                final y = await _askYear(context);
                if (y != null && !planned.contains(y)) {
                  setState(() => planned = [...planned, y]..sort());
                }
              },
            ),
          ),
          if (planned.isEmpty)
            const Text(
              'None. Green cells of Bakım_Planı come in here on import.',
              style: TextStyle(color: PL.muted, fontSize: 12),
            )
          else
            Wrap(
              spacing: 6,
              children: [
                for (final y in planned)
                  InputChip(
                    label: Text('$y'),
                    backgroundColor: PL.green.withValues(alpha: .25),
                    onDeleted: () =>
                        setState(() => planned = [...planned]..remove(y)),
                  ),
              ],
            ),
          SectionTitle(
            'Work done',
            trailing: m == null
                ? null
                : TextButton.icon(
                    icon: const Icon(Icons.add),
                    label: const Text('Record'),
                    onPressed: () => logDone(context, st, widget.car, m!),
                  ),
          ),
          if (m != null)
            for (final e in historyOf(st, widget.car, m!).reversed)
              if (e.job != null)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.build_circle, color: PL.green),
                  title: Text(
                    '${fmtDone(e.date)} · '
                    '${e.job!.title.isEmpty ? '(no title)' : e.job!.title}',
                  ),
                  subtitle: e.km == null ? null : Text('${nf(e.km)} km'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      openPage(context, JobEditor(car: widget.car, job: e.job)),
                ),
          // Undated Work done (audit BC-01): listed, never placed in time.
          if (m != null)
            for (final j in undatedDone(m!, st.jobsOf(widget.car.id)))
              ListTile(
                dense: true,
                leading: const Icon(Icons.help_outline, color: PL.orange),
                title: Text(
                  'Date not known · '
                  '${j.title.isEmpty ? '(no title)' : j.title}',
                ),
                subtitle: Text(
                  [
                    if (j.km != null) '${nf(j.km)} km',
                    'not used for the due date; it may be more recent',
                  ].join(' · '),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    openPage(context, JobEditor(car: widget.car, job: j)),
              ),
          for (final e in done.reversed)
            ListTile(
              dense: true,
              leading: const Icon(Icons.check, color: PL.muted),
              title: Text(fmtDone(e.split('|').first)),
              subtitle: Text(
                [
                  if (e.contains('|'))
                    '${nf(int.tryParse(e.split('|')[1]))} km',
                  'older entry (Excel tick or earlier log); '
                      'Review records makes it Work done',
                ].join(' · '),
              ),
              trailing: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => done = [...done]..remove(e)),
              ),
            ),
          if (done.isEmpty &&
              (m == null ||
                  (historyOf(st, widget.car, m!).isEmpty &&
                      undatedDone(m!, st.jobsOf(widget.car.id)).isEmpty)))
            const Empty('Not done yet.'),
          tf(note, 'Note', lines: 4),
        ],
      ),
    );
  }
}

Future<int?> _askYear(BuildContext context) async {
  final c = TextEditingController(text: '${DateTime.now().year}');
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Planned for which year?'),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: TextInputType.number,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, true),
          child: const Text('Add'),
        ),
      ],
    ),
  );
  final y = int.tryParse(c.text.trim());
  c.dispose();
  return ok == true && y != null && y >= 1950 && y <= 2100 ? y : null;
}

/// The plan as a year grid, like Bakım_Planı: green = planned that year,
/// ✓ = done (from Work done and older entries).
class MaintGridPage extends StatelessWidget {
  final Car car;
  const MaintGridPage({super.key, required this.car});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final items = [...st.maintOf(car.id)]
      ..sort((a, b) => a.ord.compareTo(b.ord));
    final hist = {for (final m in items) m.id: historyOf(st, car, m)};
    final now = DateTime.now().year;
    final ys = <int>{now};
    for (final m in items) {
      ys.addAll(m.planned);
      for (final e in hist[m.id]!) {
        final y = int.tryParse(
          e.date.length >= 4 ? e.date.substring(0, 4) : '',
        );
        if (y != null) ys.add(y);
      }
    }
    final years = [
      for (
        var y = ys.reduce((a, b) => a < b ? a : b);
        y <= ys.reduce((a, b) => a > b ? a : b);
        y++
      )
        y,
    ];
    Widget cell(GridCell c) => Container(
      width: 44,
      height: 30,
      margin: const EdgeInsets.all(1),
      color: switch (c) {
        GridCell.planned ||
        GridCell.plannedDone => PL.green.withValues(alpha: .45),
        _ => PL.surface2,
      },
      alignment: Alignment.center,
      child: c == GridCell.done || c == GridCell.plannedDone
          ? const Text('✓', style: TextStyle(fontWeight: FontWeight.bold))
          : null,
    );
    var group = '';
    return Scaffold(
      appBar: AppBar(title: Text('${car.title}: year grid')),
      body: items.isEmpty
          ? const Empty('No maintenance plan yet.')
          : SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const SizedBox(width: 220),
                        for (final y in years)
                          SizedBox(
                            width: 46,
                            child: Text(
                              '$y',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontWeight: y == now ? FontWeight.bold : null,
                              ),
                            ),
                          ),
                      ],
                    ),
                    for (final m in items) ...[
                      if (m.group != group && (group = m.group).isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 10, bottom: 2),
                          child: Text(
                            m.group,
                            style: const TextStyle(color: PL.muted),
                          ),
                        ),
                      Row(
                        children: [
                          SizedBox(
                            width: 220,
                            child: InkWell(
                              onTap: () => openPage(
                                context,
                                MaintEditor(car: car, item: m),
                              ),
                              child: Text(
                                m.condition
                                    ? '${m.item} (when needed)'
                                    : m.item,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          for (final y in years)
                            cell(gridCell(m, hist[m.id]!, y)),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    const Text(
                      'Green: planned that year. ✓: done. Change planned '
                      'years on the item; record work with ✓ on the plan.',
                      style: TextStyle(color: PL.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
