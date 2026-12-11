// Same job twice? (v0.29.2): each Work done record pasted from an AI chat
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
            'Each pair is a job pasted from an AI chat record and the job '
            'from your Excel on the same day (or a day apart). Merge keeps '
            'the pasted wording in the Excel job\'s note and removes the '
            'pasted copy. Costs, lines and photos of the Excel job are not '
            'touched.',
            style: TextStyle(color: PL.muted, fontSize: 12),
          ),
          if (twins.isEmpty)
            const Empty('No pasted job sits next to an Excel job.'),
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
            side('From Excel', e, [for (final l in e.lines) '• ${l.item}']),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                FilledButton(
                  onPressed: busy
                      ? null
                      : () async {
                          if (!await confirm(
                            context,
                            'Merge “${p.title}” into “${e.title}”?',
                            'The pasted wording goes into the note of '
                                '“${e.title}”, and the pasted job is '
                                'removed from Work done.',
                            ok: 'Merge',
                          )) {
                            return;
                          }
                          setState(() => busy = true);
                          final s = await st.mergeJobTwin(widget.car.id, p, e);
                          if (mounted) _result(s, 'Merging ${p.title}');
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
