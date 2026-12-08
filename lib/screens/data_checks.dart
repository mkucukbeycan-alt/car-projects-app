// Settings › Data checks: broken links between records, and the source-key
// migration that protects Excel re-imports (Phase 2). Nothing changes
// without your tap, and each run can be undone.
import 'package:material_ui/material_ui.dart';

import '../integrity.dart';
import '../reimport.dart';
import '../store.dart';
import '../sync.dart';
import '../theme.dart';
import '../widgets.dart';
import 'knowledge_export.dart';
import 'reconcile.dart';

const _kindLabel = {
  XlKind.cost: 'costs',
  XlKind.budget: 'budget lines',
  XlKind.maint: 'maintenance items',
  XlKind.job: 'jobs',
};

class DataChecksPage extends StatefulWidget {
  const DataChecksPage({super.key});
  @override
  State<DataChecksPage> createState() => _DataChecksPageState();
}

class _DataChecksPageState extends State<DataChecksPage> {
  bool busy = false;
  Future<List<MigrationLog>>? logs;
  Future<DiecastCleanup>? diecast;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    logs ??= StoreScope.of(context).migrations();
    diecast ??= StoreScope.of(context).scanDiecast();
  }

  void _done(
    SyncState s,
    String what, {
    List<String> kept = const [],
    String keptTitle = 'Kept',
  }) {
    snack(context, switch (s) {
      SyncState.failed => '$what was not completed. See Past runs below.',
      SyncState.pending => '$what: saved on this device, syncs when online.',
      SyncState.confirmed => '$what: done.',
    });
    setState(() {
      busy = false;
      logs = StoreScope.of(context).migrations();
      diecast = StoreScope.of(context).scanDiecast();
    });
    if (kept.isNotEmpty && s != SyncState.failed) {
      showDialog<void>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text('$keptTitle (${kept.length})'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final k in kept) Text('• $k')],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    String carName(String id) => st.car(id)?.title ?? 'Garage';
    final broken = brokenLinks(st);
    final keys = previewSourceKeys(st);
    final byCar = <String, Map<XlKind, int>>{};
    for (final s in keys.steps) {
      final m = byCar.putIfAbsent(s.carId, () => {});
      m[s.kind] = (m[s.kind] ?? 0) + 1;
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Data checks')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SectionTitle('Reconciliation report'),
          const Text(
            'Compare a workbook with the live records, row by row. Read only; '
            'copy the report for review.',
            style: TextStyle(color: PL.muted, fontSize: 12),
          ),
          for (final c in st.cars)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.fact_check_outlined),
              title: Text(c.title),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openPage(context, ReconcilePage(carId: c.id)),
            ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.download_outlined),
            title: const Text('Knowledge export (read-only)'),
            subtitle: const Text(
              'Every record of every car in one file, for review. Changes '
              'nothing.',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => openPage(context, const KnowledgeExportPage()),
          ),
          const SectionTitle('Links between records'),
          if (broken.isEmpty)
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.check_circle, color: PL.green),
              title: Text('Every link points at a record that exists.'),
              subtitle: Text(
                'Costs → budget lines, wishes → budget lines, job lines → '
                'costs, photos → parts, parts ↔ positions and purchases, '
                'spare parts and library → cars.',
              ),
            )
          else ...[
            Text(
              '${broken.length} link(s) point at a record that is not there. '
              'Nothing is changed here; open the record to fix it.',
              style: const TextStyle(color: PL.orange),
            ),
            for (final b in broken)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.link_off, color: PL.orange),
                title: Text(b.from),
                subtitle: Text('${carName(b.carId)} · missing ${b.link}'),
              ),
          ],
          const SectionTitle('Diecast collection'),
          FutureBuilder<DiecastCleanup>(
            future: diecast,
            builder: (context, snap) {
              final c = snap.data;
              if (snap.hasError) {
                return Text('Could not read it: ${snap.error}');
              }
              if (c == null) return const LinearProgressIndicator();
              if (c.isEmpty) {
                return const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.check_circle, color: PL.green),
                  title: Text('Nothing from this app is in your diecast list.'),
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Versions 0.11.0 to 0.12.0 kept car parts in the same '
                    'place as your diecast models. These records were '
                    'written there by this app:',
                    style: TextStyle(color: PL.orange),
                  ),
                  if (c.carParts.isNotEmpty)
                    Text(
                      '• ${c.carParts.length} car part(s): '
                      '${c.carParts.values.map((m) => m['name'] ?? '?').join(', ')}. '
                      'They move to the car parts list, same ids.',
                    ),
                  if (c.touched.isNotEmpty)
                    Text(
                      '• ${c.touched.length} diecast model(s) got car fields '
                      '(${{for (final l in c.touched.values) ...l}.join(', ')}). '
                      'Only those fields come off; diecast fields stay.',
                    ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: busy
                        ? null
                        : () async {
                            if (!await confirm(
                              context,
                              'Clean up the diecast list?',
                              'Moves the car parts and removes only the car '
                                  'fields listed. Logged.',
                              ok: 'Clean up',
                            )) {
                              return;
                            }
                            setState(() => busy = true);
                            final s = await st.runDiecastCleanup(c);
                            if (mounted) _done(s, 'Diecast cleanup');
                          },
                    child: const Text('Clean up'),
                  ),
                ],
              );
            },
          ),
          const SectionTitle('Documents into the library'),
          const Text(
            'Copies each car\'s own documents into the garage library, so '
            'every document is kept once and shows in the Library, the car\'s '
            'Documents and Search. Same ids, same files, every field kept. '
            'Logged and can be undone below. The old records are removed '
            'only when you tap the second button.',
            style: TextStyle(color: PL.muted),
          ),
          for (final c in st.cars)
            if (docCopyPlan(c.id, st.carDocsOf(c.id), st.library) case final p
                when st.carDocsOf(c.id).isNotEmpty)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(c.title),
                subtitle: Text(
                  [
                    '${p.toCopy.length} to copy',
                    '${p.copied.length} copied',
                    if (p.clashes.isNotEmpty)
                      '${p.clashes.length} left out (id already used: '
                          '${p.clashes.join(', ')})',
                  ].join(' · '),
                ),
                trailing: Wrap(
                  spacing: 4,
                  children: [
                    if (!p.isEmpty)
                      FilledButton(
                        onPressed: busy
                            ? null
                            : () async {
                                if (!await confirm(
                                  context,
                                  'Copy ${p.toCopy.length} documents of '
                                      '${c.title} into the library?',
                                  'Nothing is deleted. The car\'s Documents '
                                      'page looks the same afterwards.',
                                  ok: 'Copy',
                                )) {
                                  return;
                                }
                                setState(() => busy = true);
                                final (s, clash) = await st.runDocCopy(p);
                                if (mounted) {
                                  _done(
                                    s,
                                    'Document copy',
                                    kept: clash,
                                    keptTitle:
                                        'Left out: the library already has '
                                        'these ids',
                                  );
                                }
                              },
                        child: const Text('Copy'),
                      ),
                    if (p.isEmpty && st.copiedCarDocs(c.id).isNotEmpty)
                      OutlinedButton(
                        onPressed: busy
                            ? null
                            : () async {
                                final n = st.copiedCarDocs(c.id).length;
                                if (!await confirm(
                                  context,
                                  'Remove $n old document records?',
                                  'Only the old records of documents that are '
                                      'already in the library and still say '
                                      'the same as their library copy; any '
                                      'that differ stay and are listed. '
                                      'Files and the library copies stay. '
                                      'This cannot be undone from here.',
                                  ok: 'Remove',
                                )) {
                                  return;
                                }
                                setState(() => busy = true);
                                final (s, kept) = await st.removeCopiedCarDocs(
                                  c.id,
                                );
                                if (mounted) {
                                  _done(
                                    s,
                                    'Old records',
                                    kept: kept,
                                    keptTitle:
                                        'Kept: they differ from their '
                                        'library copy',
                                  );
                                }
                              },
                        child: const Text('Remove old'),
                      ),
                  ],
                ),
              ),
          const SectionTitle('Excel re-import protection'),
          const Text(
            'Gives each record imported from Excel a source key (its sheet '
            'and No, or what it says) and a fingerprint, so a later import '
            'finds it even if rows move. Adds two fields; changes no value, '
            'no id and no link. Logged, and can be undone below.',
            style: TextStyle(color: PL.muted),
          ),
          const SizedBox(height: 8),
          if (keys.steps.isEmpty && keys.skipped.isEmpty)
            const Text('Every imported record already has its key.')
          else ...[
            for (final MapEntry(key: car, value: m) in byCar.entries)
              Text(
                '${carName(car)}: '
                '${m.entries.map((e) => '${e.value} ${_kindLabel[e.key]}').join(', ')}',
              ),
            if (keys.skipped.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '${keys.skipped.length} record(s) share a key with another '
                'and are left out, to be checked by hand:',
                style: const TextStyle(color: PL.yellow),
              ),
              for (final (s, why) in keys.skipped)
                Text(
                  '• ${carName(s.carId)} · ${s.srcKey} ($why)',
                  style: const TextStyle(fontSize: 12),
                ),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: busy || keys.steps.isEmpty
                  ? null
                  : () async {
                      if (!await confirm(
                        context,
                        'Add source keys to ${keys.steps.length} records?',
                        'Only the two new fields srcKey and fp are written. '
                            'The run is logged and can be undone.',
                        ok: 'Add keys',
                      )) {
                        return;
                      }
                      setState(() => busy = true);
                      final s = await st.runSourceKeys(
                        keys.steps,
                        keys.skipped.length,
                      );
                      if (mounted) _done(s, 'Source keys');
                    },
              child: Text('Add source keys to ${keys.steps.length} records'),
            ),
          ],
          const SectionTitle('Past runs'),
          FutureBuilder<List<MigrationLog>>(
            future: logs,
            builder: (context, snap) {
              if (snap.hasError) {
                return Text('Could not read the log: ${snap.error}');
              }
              final l = snap.data;
              if (l == null) return const LinearProgressIndicator();
              if (l.isEmpty) return const Text('None yet.');
              return Column(
                children: [
                  for (final m in l)
                    if (m.kind == 'car-files')
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          'Files of the deleted car '
                          '${m.data['name'] ?? ''} · ${m.status}',
                        ),
                        subtitle: Text(
                          [
                            m.at.replaceFirst('T', ' ').split('.').first,
                            if ('${m.data['reason'] ?? ''}'.isNotEmpty)
                              '${m.data['reason']}',
                            if ((m.data['left'] as List?)?.isNotEmpty ?? false)
                              '${(m.data['left'] as List).length} files left',
                          ].join('\n'),
                        ),
                        trailing: m.status == 'done'
                            ? null
                            : (m.state == 'partial' || m.state == 'failed') &&
                                  st.car('${m.data['car'] ?? ''}') != null
                            ? TextButton(
                                // Stopped part way (audit IV-03).
                                onPressed: busy
                                    ? null
                                    : () async {
                                        if (!await confirm(
                                          context,
                                          'Finish deleting '
                                              '${m.data['name'] ?? 'the car'}?',
                                          'The deletion stopped part way. '
                                              'This deletes what is left of '
                                              'the car, as you asked before.',
                                          ok: 'Delete',
                                        )) {
                                          return;
                                        }
                                        setState(() => busy = true);
                                        final r = await st.deleteCar(
                                          '${m.data['car']}',
                                        );
                                        if (!mounted) return;
                                        setState(() {
                                          busy = false;
                                          logs = st.migrations();
                                        });
                                        snack(
                                          this.context,
                                          r.partial
                                              ? 'Stopped part way again '
                                                    '(${r.error}).'
                                              : r.records == SyncState.failed
                                              ? 'Not deleted: ${r.error}'
                                              : 'Deleted.',
                                        );
                                      },
                                child: const Text('Finish deleting'),
                              )
                            : TextButton(
                                onPressed: busy
                                    ? null
                                    : () async {
                                        setState(() => busy = true);
                                        final (n, left, why) = await st
                                            .retryCarFiles(m);
                                        if (!mounted) return;
                                        setState(() {
                                          busy = false;
                                          logs = st.migrations();
                                        });
                                        snack(
                                          this.context,
                                          why.isNotEmpty
                                              ? why
                                              : left.isEmpty
                                              ? 'Removed $n files.'
                                              : 'Removed $n files; '
                                                    '${left.length} still left.',
                                        );
                                      },
                                child: const Text('Clean up files'),
                              ),
                      )
                    else if (m.kind == 'protected-delete')
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          st.isInterrupted(m)
                              ? 'Deletion interrupted: ${m.data['what'] ?? ''}'
                              : '${m.data['what'] ?? 'Deletion'} · ${m.status}',
                        ),
                        subtitle: Text(
                          [
                            m.at.replaceFirst('T', ' ').split('.').first,
                            '${m.paths.length} record(s) checked',
                            if (st.isInterrupted(m))
                              'It stopped before finishing. Finish checks '
                                  'every record again and deletes only what '
                                  'is unchanged and unused; Cancel deletes '
                                  'nothing more.',
                            if ((m.data['kept'] as List?)?.isNotEmpty ?? false)
                              'Kept: ${(m.data['kept'] as List).join('; ')}',
                          ].join('\n'),
                        ),
                        trailing: !st.isInterrupted(m)
                            ? null
                            : Wrap(
                                children: [
                                  TextButton(
                                    onPressed: busy
                                        ? null
                                        : () async {
                                            setState(() => busy = true);
                                            final s = await st.cancelProtected(
                                              m,
                                            );
                                            if (mounted) _done(s, 'Cancel');
                                          },
                                    child: const Text('Cancel'),
                                  ),
                                  TextButton(
                                    onPressed: busy
                                        ? null
                                        : () async {
                                            setState(() => busy = true);
                                            final r = await st.finishProtected(
                                              m,
                                            );
                                            if (!mounted) return;
                                            setState(() {
                                              busy = false;
                                              logs = st.migrations();
                                            });
                                            snack(this.context, r.message);
                                          },
                                    child: const Text('Finish'),
                                  ),
                                ],
                              ),
                      )
                    else
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${m.kind} · ${m.paths.length} records · ${m.state}',
                        ),
                        subtitle: Text(
                          [
                            m.at.replaceFirst('T', ' ').split('.').first,
                            if (m.state == 'partial')
                              'Some batches were rejected: run the check '
                                  'again; it skips what is already there.',
                            if (m.state == 'pending')
                              'Not all of it has reached the server yet.',
                            if (m.clashes.isNotEmpty)
                              '${m.clashes.length} left out (already there)',
                          ].join('\n'),
                        ),
                        trailing:
                            m.canUndo &&
                                (m.kind == 'source-keys' ||
                                    m.kind == 'spare-copy' ||
                                    m.kind == 'docs-to-library')
                            ? TextButton(
                                onPressed: busy
                                    ? null
                                    : () async {
                                        if (!await confirm(
                                          context,
                                          'Undo this run?',
                                          m.kind == 'docs-to-library'
                                              ? 'Deletes the library copies '
                                                    'it made that are still as '
                                                    'copied. Copies edited, '
                                                    'linked to another car or '
                                                    'used as evidence stay and '
                                                    'are listed. The car\'s '
                                                    'own documents show again.'
                                              : m.kind == 'spare-copy'
                                              ? 'Deletes the inventory copies '
                                                    'it made that are still as '
                                                    'copied. Copies changed '
                                                    'since (fitted, moved, '
                                                    'linked) stay and are '
                                                    'listed. The old spare '
                                                    'parts are untouched.'
                                              : 'Removes the source keys it '
                                                    'added from '
                                                    '${m.paths.length} records.',
                                          ok: 'Undo',
                                        )) {
                                          return;
                                        }
                                        setState(() => busy = true);
                                        var kept = const <String>[];
                                        SyncState s;
                                        if (m.kind == 'docs-to-library') {
                                          (s, kept) = await st.undoDocCopy(m);
                                        } else if (m.kind == 'spare-copy') {
                                          (s, kept) = await st.undoSpareCopy(m);
                                        } else {
                                          s = await st.undoSourceKeys(m);
                                        }
                                        if (mounted) {
                                          _done(
                                            s,
                                            'Undo',
                                            kept: kept,
                                            keptTitle: 'Kept',
                                          );
                                        }
                                      },
                                child: const Text('Undo'),
                              )
                            : null,
                      ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
