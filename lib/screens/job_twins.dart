// Same job twice? (v0.29.2, widened in v0.29.4): each Work done record pasted from an AI chat
// record next to the Excel job of that day, or one day either side. You
// confirm each pair: Merge keeps the pasted wording in the Excel job's
// note (and the whole pasted record in it), moves its links and removes
// the pasted copy. "Not the same job" stops offering the pair.
import 'package:material_ui/material_ui.dart';

import '../duplicates.dart';
import '../format.dart';
import '../models.dart';
import '../store.dart';
import '../sync.dart';
import '../theme.dart';
import '../widgets.dart';

class JobTwinsPage extends StatefulWidget {
  final Car car;
  const JobTwinsPage({super.key, required this.car});
  @override
  State<JobTwinsPage> createState() => _JobTwinsPageState();
}

class _JobTwinsPageState extends State<JobTwinsPage> {
  /// The Excel job picked per pasted job, when it has several candidates.
  final pick = <String, String>{};
  bool busy = false;

  void _result(SyncState s, String what) {
    snack(context, switch (s) {
      SyncState.failed => '$what was not saved.',
      SyncState.pending => '$what: saved on this device, syncs when online.',
      SyncState.confirmed => '$what: done.',
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = widget.car;
    final twins = jobTwins(st.jobsOf(car.id));
    return Scaffold(
      appBar: AppBar(title: Text('Same job twice? · ${car.title}')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          const Text(
            'Each pair is a job with no costs or parts (often pasted from '
            'an AI chat record) and a job that may be the same work, a few '
            'days apart or with the same words. Merge keeps the first '
            'one\'s wording in the second one\'s note and removes the first. '
            'Costs, lines and photos of the kept job are not touched. Any '
            'pair missed here: open the job without costs and use Merge '
            'into another job.',
            style: TextStyle(color: PL.muted, fontSize: 12),
          ),
          if (twins.isEmpty)
            const Empty('No job looks like a copy of another.'),
          for (final t in twins) _pair(context, st, t),
        ],
      ),
    );
  }

  Widget _pair(BuildContext context, Store st, JobTwin t) {
    final p = t.pasted;
    final e =
        t.excel.where((x) => x.id == pick[p.id]).firstOrNull ?? t.excel.first;
    final from = '${p.data['from'] ?? ''}'.trim();
    Widget side(String label, Job j, List<String> extra) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: PL.muted, fontSize: 11)),
        Text(j.title.isEmpty ? '(no title)' : j.title, style: PL.heading(16)),
        Text(
          j.tarih.isEmpty ? 'Date not known' : fmtD(j.tarih),
          style: const TextStyle(color: PL.muted, fontSize: 12),
        ),
        for (final x in extra) Text(x, style: const TextStyle(fontSize: 12)),
      ],
    );
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            side('Pasted${from.isEmpty ? '' : ' from $from'}', p, [
              if (p.note.trim().isNotEmpty) p.note.trim(),
            ]),
            const Divider(height: 20),
            if (t.excel.length > 1)
              DropdownButton<String>(
                isExpanded: true,
                value: e.id,
                items: [
                  for (final x in t.excel)
                    DropdownMenuItem(
                      value: x.id,
                      child: Text(
                        '${fmtD(x.tarih)} · ${x.title}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => pick[p.id] = v ?? e.id),
              ),
            side(isExcelJob(e) ? 'From Excel' : 'Kept', e, [
              for (final l in e.lines) '• ${l.item}',
            ]),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                FilledButton(
                  onPressed: busy
                      ? null
                      : () async {
                          setState(() => busy = true);
                          await mergeJobFlow(context, widget.car, p, e);
                          if (mounted) setState(() => busy = false);
                        },
                  child: const Text('Merge'),
                ),
                OutlinedButton(
                  onPressed: busy
                      ? null
                      : () async {
                          setState(() => busy = true);
                          final s = await st.notJobTwin(widget.car.id, p, e);
                          if (mounted) _result(s, 'Kept both');
                        },
                  child: const Text('Not the same job'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks, then merges [from] into [into] (Store.mergeJobTwin). True when
/// merged.
Future<bool> mergeJobFlow(
  BuildContext context,
  Car car,
  Job from,
  Job into,
) async {
  if (!await confirm(
    context,
    'Merge “${from.title}” into “${into.title}”?',
    'The wording of “${from.title}” goes into the note of '
        '“${into.title}”, and “${from.title}” is removed from Work done. '
        'Costs and lines of “${into.title}” are not touched.',
    ok: 'Merge',
  )) {
    return false;
  }
  if (!context.mounted) return false;
  final s = await StoreScope.of(context).mergeJobTwin(car.id, from, into);
  if (context.mounted) {
    snack(context, switch (s) {
      SyncState.failed => 'Merging ${from.title} was not saved.',
      SyncState.pending => 'Merged on this device, syncs when online.',
      SyncState.confirmed => 'Merged into ${into.title}.',
    });
  }
  return s != SyncState.failed;
}

/// Pick the job [from] is a copy of, by hand (v0.29.4), then merge.
Future<bool> pickAndMergeJob(BuildContext context, Car car, Job from) async {
  final st = StoreScope.of(context);
  final targets = mergeTargets(from, st.jobsOf(car.id));
  final into = await showModalBottomSheet<Job>(
    context: context,
    isScrollControlled: true,
    builder: (s) => SafeArea(
      child: SizedBox(
        height: MediaQuery.of(s).size.height * .7,
        child: Column(
          children: [
            const ListTile(
              title: Text('Merge into which job?'),
              subtitle: Text('Closest day first'),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final e in targets)
                    ListTile(
                      dense: true,
                      title: Text(e.title.isEmpty ? '(no title)' : e.title),
                      subtitle: Text(
                        [
                          e.tarih.isEmpty ? 'Date not known' : fmtD(e.tarih),
                          if (isExcelJob(e)) 'Excel',
                          if (e.lines.isNotEmpty) '${e.lines.length} lines',
                        ].join(' · '),
                      ),
                      onTap: () => Navigator.pop(s, e),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
  if (into == null || !context.mounted) return false;
  return mergeJobFlow(context, car, from, into);
}
