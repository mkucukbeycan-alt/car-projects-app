// Review of maintenance records (ADR-5, ADR-8, Phase 5). Proposals only:
// each record changes when you choose, one at a time, and every move can be
// undone here.
import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../hdate.dart';
import '../models.dart';
import '../review.dart';
import '../store.dart';
import '../sync.dart';
import '../theme.dart';
import '../widgets.dart';
import 'jobs.dart' show JobEditor;
import 'maint.dart' show fmtDone;
import 'notebook.dart' show WishEditor;

/// Records waiting for review on [car].
int reviewCount(Store st, Car car) =>
    st.wishOf(car.id).where(looksDone).length +
    legacyEntries(st.maintOf(car.id)).length;

class MaintReviewPage extends StatelessWidget {
  final Car car;
  const MaintReviewPage({super.key, required this.car});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final wishes = st.wishOf(car.id).where(looksDone).toList();
    final items = st.maintOf(car.id);
    final legacy = legacyEntries(items);
    final jobs = st.jobsOf(car.id);
    final moved = [
      for (final m in items)
        for (final x in m.doneMoved) (m, x),
    ];
    void done(SyncState s, String what) => snack(context, switch (s) {
      SyncState.failed => '$what was not saved. Try again.',
      SyncState.pending => '$what: saved on this device, syncs when online.',
      SyncState.confirmed => '$what: done.',
    });
    return Scaffold(
      appBar: AppBar(title: const Text('Review records')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          const Text(
            'Suggestions only. Nothing changes until you choose, one record '
            'at a time, and each move can be undone at the bottom.',
            style: TextStyle(color: PL.muted, fontSize: 12),
          ),
          SectionTitle(
            'Wishlist items that read like work done (${wishes.length})',
          ),
          if (wishes.isEmpty)
            const Text('None.', style: TextStyle(color: PL.muted)),
          for (final w in wishes)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      onTap: () =>
                          openPage(context, WishEditor(car: car, item: w)),
                      child: Text(w.title, style: PL.heading(16)),
                    ),
                    Text(
                      [
                        if (w.why.isNotEmpty) w.why,
                        if (w.note.isNotEmpty) w.note,
                        if (w.from.isNotEmpty) 'From ${w.from}',
                        w.status,
                      ].join(' · '),
                      style: const TextStyle(color: PL.muted, fontSize: 12),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [
                        FilledButton.tonal(
                          onPressed: () async {
                            final r = await _askWork(context, st, car, w);
                            if (r == null) return;
                            final s = await st.wishToWork(
                              car.id,
                              w,
                              date: r.$1,
                              km: r.$2,
                              maint: r.$3,
                            );
                            if (context.mounted) done(s, w.title);
                          },
                          child: const Text('Record as Work done…'),
                        ),
                        OutlinedButton(
                          onPressed: () => st.keepWish(car.id, w),
                          child: const Text('Keep in the wishlist'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          SectionTitle('Older done entries (${legacy.length})'),
          const Text(
            'Ticks from Bakım_Planı and entries logged before Work done '
            'records. Each becomes a Work done record, or a link to one '
            'that is the same service.',
            style: TextStyle(color: PL.muted, fontSize: 12),
          ),
          if (legacy.isEmpty)
            const Text('None.', style: TextStyle(color: PL.muted)),
          for (final (m, e) in legacy)
            _LegacyTile(car: car, m: m, entry: e, jobs: jobs, done: done),
          if (moved.isNotEmpty) ...[
            SectionTitle('Moved (${moved.length})'),
            for (final (m, x) in moved)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(m.item),
                subtitle: Text(
                  '${fmtDone(x.split('→').first.split('|').first)} → '
                  '${jobs.where((j) => j.id == x.split('→').last).firstOrNull?.title ?? 'Work done'}',
                ),
                trailing: TextButton(
                  onPressed: () async {
                    final (s, why) = await st.undoMoveDone(car.id, m, x);
                    if (!context.mounted) return;
                    if (s == SyncState.failed && why.isNotEmpty) {
                      snack(context, 'Undo: ${why.join(', ')}.');
                    } else if (why.isEmpty || s == SyncState.failed) {
                      done(s, 'Undo');
                    } else {
                      snack(
                        context,
                        'Tick back. The Work done record was kept (only '
                        'unlinked): ${why.join(', ')}.',
                      );
                    }
                  },
                  child: const Text('Undo'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _LegacyTile extends StatelessWidget {
  final Car car;
  final MaintItem m;
  final String entry;
  final List<Job> jobs;
  final void Function(SyncState, String) done;
  const _LegacyTile({
    required this.car,
    required this.m,
    required this.entry,
    required this.jobs,
    required this.done,
  });

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final date = entry.split('|').first;
    final km = entry.contains('|') ? entry.split('|')[1] : '';
    final same = suggestJob(m, date, jobs);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(m.item, style: PL.heading(16)),
            Text(
              [
                fmtDone(date),
                if (km.isNotEmpty) '${nf(int.tryParse(km))} km',
                if (m.group.isNotEmpty) m.group,
              ].join(' · '),
              style: const TextStyle(color: PL.muted, fontSize: 12),
            ),
            if (same != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: InkWell(
                  onTap: () =>
                      openPage(context, JobEditor(car: car, job: same)),
                  child: Text(
                    'Probably the same service: ${fmtD(same.tarih)} '
                    '"${same.title}"',
                    style: const TextStyle(color: PL.yellow, fontSize: 12),
                  ),
                ),
              ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                if (same != null)
                  FilledButton.tonal(
                    onPressed: () async {
                      final s = await st.moveDone(car.id, m, entry, link: same);
                      if (context.mounted) done(s, m.item);
                    },
                    child: const Text('Link to that record'),
                  ),
                OutlinedButton(
                  onPressed: () async {
                    final s = await st.moveDone(car.id, m, entry);
                    if (context.mounted) done(s, m.item);
                  },
                  child: const Text('Make a Work done record'),
                ),
                TextButton(
                  onPressed: () async {
                    final j = await _pickJob(context, jobs, date);
                    if (j == null) return;
                    final s = await st.moveDone(car.id, m, entry, link: j);
                    if (context.mounted) done(s, m.item);
                  },
                  child: const Text('Link to another…'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<Job?> _pickJob(BuildContext context, List<Job> jobs, String date) {
  final y = date.length >= 4 ? date.substring(0, 4) : '';
  final list = [...jobs]
    ..sort((a, b) {
      final ay = a.tarih.startsWith(y) ? 0 : 1,
          by = b.tarih.startsWith(y) ? 0 : 1;
      return ay != by ? ay - by : b.tarih.compareTo(a.tarih);
    });
  return showDialog<Job>(
    context: context,
    builder: (d) => SimpleDialog(
      title: const Text('Which Work done record?'),
      children: [
        for (final j in list.take(60))
          SimpleDialogOption(
            onPressed: () => Navigator.pop(d, j),
            child: Text('${fmtD(j.tarih)} · ${j.title}'),
          ),
        if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('No Work done records yet.'),
          ),
      ],
    ),
  );
}

/// Asks when the wishlist item was done, the km, and which maintenance
/// items it carried out. Null when cancelled.
Future<(String, int?, List<String>)?> _askWork(
  BuildContext context,
  Store st,
  Car car,
  WishItem w,
) async {
  var date = parseHistDate('${w.title} ${w.note} ${w.why}');
  final items = st.maintOf(car.id);
  final sug = suggestMaint('${w.title} ${w.why}', items);
  final pick = <String>{if (sug.isNotEmpty) sug.first.id};
  final km = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, set) => AlertDialog(
        title: Text('Work done: ${w.title}'),
        content: SizedBox(
          width: 420,
          child: ListView(
            shrinkWrap: true,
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
                  if (p != null) set(() => date = p);
                },
              ),
              TextField(
                controller: km,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Km (optional)',
                  suffixText: 'km',
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Maintenance plan items it carried out',
                style: TextStyle(color: PL.muted),
              ),
              for (final m in [...sug, ...items.where((x) => !sug.contains(x))])
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: pick.contains(m.id),
                  onChanged: (v) =>
                      set(() => v == true ? pick.add(m.id) : pick.remove(m.id)),
                  title: Text(m.item),
                  subtitle: Text(
                    m.condition ? 'Condition-based' : m.every,
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Record'),
          ),
        ],
      ),
    ),
  );
  final k = int.tryParse(km.text.replaceAll(RegExp(r'[.,\s]'), ''));
  km.dispose();
  if (ok != true) return null;
  return (date, k, pick.toList());
}
