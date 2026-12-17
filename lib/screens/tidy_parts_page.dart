// The owner's check of one car's parts list (2026-12-15): facts stored as
// parts, pieces of an engine stored on the car on their own, lines still
// under the old "Drivetrain", and possible double counts. Everything is
// a proposal: nothing moves until the owner presses Move, and only the
// ticked lines move (rules in lib/tidy_parts.dart).
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import '../sync.dart' show SyncState;
import '../systems.dart';
import '../theme.dart';
import '../tidy_parts.dart';
import '../widgets.dart';
import 'part_record.dart';

/// The three systems an old "Drivetrain" line can go to.
const drivetrainSplit = ['Engine', 'Transmission', 'Driveline'];

class TidyPartsPage extends StatefulWidget {
  final Car car;
  const TidyPartsPage({super.key, required this.car});
  @override
  State<TidyPartsPage> createState() => _TidyPartsPageState();
}

class _TidyPartsPageState extends State<TidyPartsPage> {
  final unticked = <String>{};
  final picked = <String, String>{}; // line id -> system the owner chose
  bool busy = false;

  /// Parts marked fitted on off-car lines: item id -> 'spare' or 'car';
  /// [skip] holds the unticked ones (owner 2026-12-17).
  final choice = <String, String>{};
  final skip = <String>{};

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = widget.car;
    final lines = st.buildOf(car.id);
    final all = tidyProposals(lines);
    final doubles = doubleCounts(lines);
    final offFit = stateMismatches(lines, st.items);
    final ticked = [
      for (final p in all)
        if (!unticked.contains(p.line.id)) p,
    ];
    List<TidyProposal> of(TidyKind k) => [
      for (final p in all)
        if (p.kind == k) p,
    ];
    Widget section(String title, String help, List<TidyProposal> list) =>
        list.isEmpty
        ? const SizedBox.shrink()
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionTitle('$title (${list.length})'),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Text(help, style: const TextStyle(color: PL.muted)),
              ),
              for (final p in list) _row(p),
            ],
          );
    return Scaffold(
      appBar: AppBar(title: Text('Check ${car.title}')),
      bottomNavigationBar: all.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  icon: const Icon(Icons.done_all),
                  label: Text(
                    ticked.isEmpty
                        ? 'Nothing ticked'
                        : 'Move ${ticked.length} ticked '
                              'line${ticked.length == 1 ? '' : 's'}',
                  ),
                  onPressed: ticked.isEmpty || busy
                      ? null
                      : () async {
                          setState(() => busy = true);
                          final s = await st.tidyBuild(car.id, [
                            for (final p in ticked)
                              (p.line, p.changes(system: picked[p.line.id])),
                          ]);
                          if (!mounted) return;
                          setState(() => busy = false);
                          if (s != SyncState.failed) {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Moved ${ticked.length} '
                                  'line${ticked.length == 1 ? '' : 's'}. '
                                  'Each can be changed back on its page.',
                                ),
                              ),
                            );
                          }
                        },
                ),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              all.isEmpty && doubles.isEmpty && offFit.isEmpty
                  ? 'Nothing to check: every line is a part, pieces sit on '
                        'their unit and nothing is under the old Drivetrain.'
                  : 'These lines look out of place. Nothing moves until you '
                        'press Move at the bottom, and only the ticked lines '
                        'move. Untick anything that is wrong.',
            ),
          ),
          section(
            'Facts, not parts',
            'A number or a colour cannot be fitted or taken off. These leave '
                'the parts list and are kept as facts, on the engine where '
                'they belong to it.',
            of(TidyKind.fact),
          ),
          section(
            'Pieces of a unit',
            'These are bolted to an engine, gearbox or axle. Put on it, they '
                'come off the car with it.',
            of(TidyKind.onUnit),
          ),
          section(
            'Filed under the old Drivetrain',
            'Drivetrain is now three groups. Pick the right one for each.',
            of(TidyKind.refile),
          ),
          if (offFit.isNotEmpty) ..._offFit(st, car, offFit),
          if (doubles.isNotEmpty) ...[
            SectionTitle('Possible double counts (${doubles.length})'),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Text(
                'Nothing changes unless you merge. Open a line to delete or '
                'merge it if it really is the same part twice.',
                style: TextStyle(color: PL.muted),
              ),
            ),
            for (final d in doubles)
              Card(
                margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                      child: Text(
                        d.sameUnit
                            ? 'The same ${unitSystem(d.lines.first).toLowerCase()} '
                                  'on ${d.lines.length} lines?'
                            : d.samePhysical
                            ? 'One physical part on ${d.lines.length} lines '
                                  '(${st.item(d.what)?.name ?? 'part'})'
                            : '${d.what} is on the list ${d.lines.length} '
                                  'times (${d.lines.first.where})',
                        style: const TextStyle(color: PL.orange),
                      ),
                    ),
                    if (d.sameUnit && d.lines.length == 2)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                        child: Builder(
                          builder: (context) {
                            final keep = keepOf(d.lines, lines);
                            final gone = d.lines.firstWhere(
                              (b) => b.id != keep.id,
                            );
                            return OutlinedButton.icon(
                              key: ValueKey('merge-${gone.id}'),
                              icon: const Icon(Icons.call_merge, size: 18),
                              label: Text(
                                'Merge ${gone.name} into ${keep.name}',
                              ),
                              onPressed: () => confirmMergeBuild(
                                context,
                                st,
                                car,
                                keep,
                                gone,
                              ),
                            );
                          },
                        ),
                      ),
                    for (final b in d.lines)
                      ListTile(
                        dense: true,
                        title: Text(b.name),
                        subtitle: Text(
                          [
                            b.system,
                            b.number,
                            b.where,
                          ].where((x) => x.isNotEmpty).join(' · '),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => openPage(
                          context,
                          PartRecordPage(car: car, itemId: b.id),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  List<Widget> _offFit(Store st, Car car, List<StateMismatch> list) {
    final ticked = [
      for (final m in list)
        if (!skip.contains(m.item.id)) m,
    ];
    return [
      SectionTitle('Physical part does not match its line (${list.length})'),
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 4),
        child: Text(
          'Make it a spare: the part goes to In stock and stays linked to '
          'the line; its fitting is cancelled in its history, nothing is '
          'deleted. It\'s on the car: the line becomes Installed instead. '
          'Nothing changes until you press Fix.',
          style: TextStyle(color: PL.muted),
        ),
      ),
      for (final m in list)
        Builder(
          builder: (context) {
            final id = m.item.id;
            final on = !skip.contains(id);
            final c = m.removed ? 'spare' : (choice[id] ?? 'spare');
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CheckboxListTile(
                  key: ValueKey('fix-$id'),
                  value: on,
                  controlAffinity: ListTileControlAffinity.leading,
                  onChanged: (v) => setState(
                    () => v == true ? skip.remove(id) : skip.add(id),
                  ),
                  title: Text(m.item.name),
                  subtitle: Text(
                    'on ${m.line.name} (${m.line.where}) · ${m.label}',
                    style: TextStyle(color: on ? PL.orange : PL.muted),
                  ),
                ),
                if (on && !m.removed)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(56, 0, 16, 6),
                    child: Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          key: ValueKey('spare-$id'),
                          label: const Text('Make it a spare'),
                          selected: c == 'spare',
                          onSelected: (_) =>
                              setState(() => choice[id] = 'spare'),
                        ),
                        ChoiceChip(
                          key: ValueKey('car-$id'),
                          label: const Text('It\'s on the car'),
                          selected: c == 'car',
                          onSelected: (_) => setState(() => choice[id] = 'car'),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: FilledButton.icon(
          key: const Key('fix-offfit'),
          icon: const Icon(Icons.build_outlined),
          label: Text(
            ticked.isEmpty ? 'Nothing ticked' : 'Fix ${ticked.length} ticked',
          ),
          onPressed: ticked.isEmpty || busy
              ? null
              : () async {
                  setState(() => busy = true);
                  final done = <String>{};
                  await Future.wait([
                    for (final m in ticked)
                      if (!m.removed && choice[m.item.id] == 'car')
                        if (done.add(m.line.id))
                          st.lineOnCar(car.id, m.line)
                        else
                          Future.value()
                      else
                        st.spareOnLine(m.item, car.id, m.line),
                  ]);
                  if (!mounted) return;
                  setState(() => busy = false);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Fixed ${ticked.length}. "Fit a part I have…" on a '
                        'line fits a part again.',
                      ),
                    ),
                  );
                },
        ),
      ),
    ];
  }

  Widget _row(TidyProposal p) {
    final b = p.line;
    final on = !unticked.contains(b.id);
    final sys = picked[b.id] ?? p.system;
    final label = p.kind == TidyKind.refile
        ? 'Was Drivetrain, goes under $sys'
        : p.label;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CheckboxListTile(
          value: on,
          controlAffinity: ListTileControlAffinity.leading,
          onChanged: (v) => setState(
            () => v == true ? unticked.remove(b.id) : unticked.add(b.id),
          ),
          title: Text(b.name),
          subtitle: Text(
            [
              if (b.number.isNotEmpty) b.number,
              if (p.kind != TidyKind.refile && b.system.isNotEmpty) b.system,
              label,
            ].join(' · '),
            style: TextStyle(color: on ? PL.yellow : PL.muted),
          ),
          secondary: IconButton(
            tooltip: 'Open',
            icon: const Icon(Icons.open_in_new, size: 20),
            onPressed: () => openPage(
              context,
              PartRecordPage(car: widget.car, itemId: b.id),
            ),
          ),
        ),
        if (p.kind == TidyKind.refile && on)
          Padding(
            padding: const EdgeInsets.fromLTRB(64, 0, 16, 6),
            child: Wrap(
              spacing: 6,
              children: [
                for (final s in drivetrainSplit)
                  ChoiceChip(
                    avatar: Icon(systemIcons[s], size: 16),
                    label: Text(s),
                    selected: sys == s,
                    onSelected: (_) => setState(() => picked[b.id] = s),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
