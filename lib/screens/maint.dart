// The maintenance plan of one car: each job, its interval, when it was last
// done and when it is due next. Logging a job takes two taps.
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

Color dueColor(DueState s) => switch (s) {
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
  ];
  return parts.join(' ');
}

String fmtDone(String d) => d.length == 4 ? d : fmtD(d);

/// Asks the date (and km) a job was done; returns the stored entry.
Future<String?> askDone(BuildContext context, MaintItem m, Car car) async {
  var date = todayStr();
  final km = TextEditingController(text: car.km?.toString() ?? '');
  var yearOnly = false;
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
              label: Text(yearOnly ? date.substring(0, 4) : fmtD(date)),
              onPressed: () async {
                final p = await pickDate(d, date);
                if (p != null) set(() => date = p);
              },
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: yearOnly,
              onChanged: (v) => set(() => yearOnly = v ?? false),
              title: const Text('I only know the year'),
            ),
            TextField(
              controller: km,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Km (optional)',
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
  if (ok != true) return null;
  final k = int.tryParse(km.text.replaceAll(RegExp(r'[.,\s]'), ''));
  return doneEntry(yearOnly ? date.substring(0, 4) : date, k);
}

Future<void> logDone(
  BuildContext context,
  Store st,
  Car car,
  MaintItem m,
) async {
  final e = await askDone(context, m, car);
  if (e == null) return;
  // Audit S2-M4: wait briefly for the save; never claim success for a
  // rejected write, and report a late rejection (see sync.dart).
  final (state, err) = await settle(
    st.maintRef(car.id).doc(m.id).update({
      'done': ([...m.done, e]..sort()),
    }),
    onLateError: (x) => st.reportSyncError('Logging ${m.item}', x),
  );
  if (state == SyncState.failed) {
    st.reportSyncError('Logging ${m.item}', err!);
    if (context.mounted) snack(context, 'Not logged: $err');
    return;
  }
  // Keep the car's odometer up to date when a newer reading is given.
  final km = int.tryParse(e.contains('|') ? e.split('|')[1] : '');
  if (km != null && (car.km == null || km > car.km!)) {
    st.saveCar({'km': km, 'kmTarih': e.split('|').first}, id: car.id);
  }
  st.logChange(
    car.id,
    'Maintenance done: ${m.item} (${fmtDone(e)})',
    group: m.group.isEmpty ? 'Maintenance' : m.group,
  );
  if (context.mounted) {
    snack(
      context,
      state == SyncState.pending
          ? 'Logged on this device (syncs when online): ${m.item}'
          : 'Logged: ${m.item}',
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
    final every = [for (final m in items) dueOf(m, today, carKm: car.km)];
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
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Text(
                'Tap ✓ to log a job as done. Tap a job to change its interval '
                'or past entries.',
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
          if (m.every.isNotEmpty) m.every,
          if (m.lastDone != null) 'last ${fmtDone(m.lastDone!)}',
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
  late List<String> done = [...?m?.done];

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
        title: Text(m == null ? 'Add maintenance job' : 'Maintenance job'),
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
          SectionTitle(
            'Done',
            trailing: TextButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Add'),
              onPressed: () async {
                final e = await askDone(
                  context,
                  m ?? MaintItem('', {'item': item.text}),
                  widget.car,
                );
                if (e != null) setState(() => done = [...done, e]..sort());
              },
            ),
          ),
          for (final e in done.reversed)
            ListTile(
              dense: true,
              leading: const Icon(Icons.check, color: PL.green),
              title: Text(fmtDone(e.split('|').first)),
              subtitle: e.contains('|')
                  ? Text('${nf(int.tryParse(e.split('|')[1]))} km')
                  : null,
              trailing: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => done = [...done]..remove(e)),
              ),
            ),
          if (done.isEmpty) const Empty('Not logged yet.'),
          tf(note, 'Note', lines: 4),
        ],
      ),
    );
  }
}
