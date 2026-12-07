// The source-to-app reconciliation report (Phase 7): pick a workbook, see
// every row as imported, transformed, conflicting, omitted or app only,
// and copy the report for review. Nothing is written here except the
// "Add as planned work" choices you tap, one budget line at a time.
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:garage_money/garage_money.dart' show todayStr;
import 'package:material_ui/material_ui.dart';

import '../importer.dart';
import '../inventory.dart';
import '../models.dart';
import '../progress.dart';
import '../reconcile.dart';
import '../reimport.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'import_page.dart';

Color recColor(RecState s) => switch (s) {
  RecState.imported => PL.green,
  RecState.transformed => PL.blue,
  RecState.conflicting => PL.orange,
  RecState.omitted => PL.yellow,
  RecState.appOnly => PL.muted,
};

/// Records of [car] that came from pasted AI records, by kind.
Map<String, int> aiRecordsOf(Store st, Car car) => {
  'Build sheet': st.buildOf(car.id).where((b) => b.src == 'record').length,
  'Wishlist': st.wishOf(car.id).where((w) => w.src == 'record').length,
  'Notebook': st.notesOf(car.id).where((n) => n.src == 'record').length,
  'Work done': st.jobsOf(car.id).where((j) => j.src == 'record').length,
  'Maintenance plan': st.maintOf(car.id).where((m) => m.src == 'record').length,
};

class ReconcilePage extends StatefulWidget {
  final String carId;
  const ReconcilePage({super.key, required this.carId});
  @override
  State<ReconcilePage> createState() => _ReconcilePageState();
}

class _ReconcilePageState extends State<ReconcilePage> {
  ImportPlan? book;
  String? err;
  RecState? only;

  Future<void> _pick() async {
    final f = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['xlsx'],
    );
    if (f == null) return;
    try {
      final p = parseWorkbook(f.name, await f.xFile.readAsBytes());
      setState(() {
        book = p;
        err = null;
      });
    } catch (e) {
      setState(() {
        book = null;
        err = e is FormatException ? e.message : 'Could not read this file: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = st.car(widget.carId);
    if (car == null) return const DeletedCarPage();
    final rows = book == null
        ? const <RecRow>[]
        : reconcile(st.planImport(book!, car.id));
    final counts = recCounts(rows);
    final priced = pricedWithoutWork(st.wishOf(car.id), st.budgetOf(car.id));
    final shared = sharedBudgetLines(st.wishOf(car.id));
    final queue = reviewQueue(
      wishes: st.wishOf(car.id),
      maint: st.maintOf(car.id),
      budgets: st.budgetOf(car.id),
      unlinkedPurchases: unlinkedPurchases({
        car.id: st.costsOf(car.id),
      }, st.items).length,
    );
    final ai = aiRecordsOf(st, car);
    return Scaffold(
      appBar: AppBar(
        title: Text('${car.title}: reconciliation'),
        actions: [
          if (book != null)
            IconButton(
              tooltip: 'Copy the report',
              icon: const Icon(Icons.copy_all_outlined),
              onPressed: () async {
                await Clipboard.setData(
                  ClipboardData(
                    text: reconcileText(
                      car: car.title,
                      file: book!.fileName,
                      today: todayStr(),
                      rows: rows,
                      queue: queue,
                      aiRecords: ai,
                    ),
                  ),
                );
                if (context.mounted) {
                  snack(context, 'Report copied, ready to paste for review.');
                }
              },
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          const Text(
            'Compares a workbook with the live records, row by row, with the '
            're-import engine. Read only: to take a change, use Import with '
            'its preview, or the review lists.',
            style: TextStyle(color: PL.muted, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              FilledButton.icon(
                icon: const Icon(Icons.table_view_outlined),
                label: Text(
                  book == null ? 'Pick the workbook' : book!.fileName,
                ),
                onPressed: _pick,
              ),
              if (book != null)
                OutlinedButton(
                  onPressed: () => openPage(context, ImportPage(carId: car.id)),
                  child: const Text('Open the import preview'),
                ),
            ],
          ),
          if (err != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(err!, style: const TextStyle(color: PL.red)),
            ),
          if (book != null) ...[
            const SectionTitle('Rows'),
            for (final k in XlKind.values)
              if (counts[k] != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(width: 120, child: Text(xlSheet[k]!)),
                      for (final s in RecState.values)
                        if ((counts[k]![s] ?? 0) > 0)
                          Pill('${s.label} ${counts[k]![s]}', recColor(s)),
                    ],
                  ),
                ),
            const SizedBox(height: 6),
            ChoiceRow(
              [for (final s in RecState.values) s.label],
              only?.label ?? '',
              (v) => setState(() {
                final s = RecState.values.firstWhere((x) => x.label == v);
                only = only == s ? null : s;
              }),
            ),
            for (final r in rows)
              if (only == null ? r.state != RecState.imported : r.state == only)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    width: 4,
                    height: 32,
                    color: recColor(r.state),
                  ),
                  minLeadingWidth: 4,
                  title: Text('${xlSheet[r.kind]} · ${r.label}'),
                  subtitle: Text(
                    [r.state.help, ...r.detail].join('\n'),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            if (only == null && rows.every((r) => r.state == RecState.imported))
              const Text('Every row is in the app as in Excel.'),
          ],
          const SectionTitle('From pasted AI records'),
          Text(
            ai.values.every((n) => n == 0)
                ? 'None.'
                : [
                    for (final MapEntry(:key, :value) in ai.entries)
                      if (value > 0) '$key: $value',
                  ].join(' · '),
          ),
          const SectionTitle('Open review lists'),
          for (final MapEntry(:key, :value) in queue.entries)
            Text('$key: $value'),
          if (priced.isNotEmpty) ...[
            const SectionTitle('Priced work not in planned work'),
            const Text(
              'Restoration progress counts planned work only (DEF-04). These '
              'budget lines have no planned-work item. Add one if the line is '
              'work on the car; leave it if it is not (e.g. a purchase).',
              style: TextStyle(color: PL.muted, fontSize: 12),
            ),
            for (final b in priced)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(b.item),
                subtitle: Text(b.note.isEmpty ? 'Budget line' : b.note),
                trailing: PopupMenuButton<String>(
                  tooltip: 'Add as planned work',
                  onSelected: (s) async {
                    if (s == 'link') {
                      final w = await _pickWish(context, st.wishOf(car.id));
                      if (w != null) st.linkWishBudget(car.id, w, b);
                      return;
                    }
                    st.saveWish(car.id, {
                      'title': b.item,
                      'must': true,
                      'status': s,
                      'budget': b.id,
                      'from': 'Budget',
                      'ord': DateTime.now().millisecondsSinceEpoch,
                    });
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'link',
                      child: Text('Link to an existing item…'),
                    ),
                    PopupMenuItem(
                      value: 'Planned',
                      child: Text('Add as planned work'),
                    ),
                    PopupMenuItem(
                      value: 'In progress',
                      child: Text('Add as in progress'),
                    ),
                    PopupMenuItem(value: 'Done', child: Text('Add as done')),
                  ],
                ),
              ),
          ],
          if (shared.isNotEmpty) ...[
            const SectionTitle('Same budget line on more than one item'),
            const Text(
              'These planned-work items share a budget line. That is allowed '
              '(the amount counts once), but it can mean the same work is '
              'listed twice. Nothing is merged or deleted here.',
              style: TextStyle(color: PL.muted, fontSize: 12),
            ),
            for (final MapEntry(:key, :value) in shared.entries) ...[
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  st
                          .budgetOf(car.id)
                          .where((b) => b.id == key)
                          .firstOrNull
                          ?.item ??
                      'Budget line',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              for (final w in value)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(w.title),
                  subtitle: Text(
                    [
                      w.status,
                      if (w.from.isNotEmpty) 'from ${w.from}',
                    ].join(' · '),
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }
}

/// Lets the owner choose an active planned-work item to link a budget
/// line to (instead of adding a second item for the same work).
Future<WishItem?> _pickWish(BuildContext context, List<WishItem> wishes) {
  final list = [
    for (final w in wishes)
      if (w.active) w,
  ]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
  return showDialog<WishItem>(
    context: context,
    builder: (c) => SimpleDialog(
      title: const Text('Link to which item?'),
      children: [
        if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('No open planned work.'),
          ),
        for (final w in list)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, w),
            child: Text(
              w.budget.isEmpty ? w.title : '${w.title} (has a budget line)',
            ),
          ),
      ],
    ),
  );
}
