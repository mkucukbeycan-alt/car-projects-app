// Duplicate review of planned work (ADR-10, Phase 5b). The owner looks at
// two items and chooses: same work (combine; the other item is kept as
// Merged and can be undone), part of it (make one a task of the other), or
// different work (keep both; not suggested again). Nothing is automatic.
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../packages.dart';
import '../store.dart';
import '../sync.dart';
import '../theme.dart';
import '../widgets.dart';
import 'notebook.dart' show WishEditor;

String _line(WishItem w) => [
  w.status,
  if (w.must) 'must do',
  if (w.from.isNotEmpty) 'from ${w.from}',
].join(' · ');

/// Lets the owner pick another planned-work item to compare [w] with.
Future<WishItem?> pickOtherWish(
  BuildContext context,
  WishItem w,
  List<WishItem> wishes,
) {
  final list = [
    for (final o in wishes)
      if (o.id != w.id && !o.merged) o,
  ]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
  return showDialog<WishItem>(
    context: context,
    builder: (c) => SimpleDialog(
      title: const Text('Compare with which item?'),
      children: [
        for (final o in list)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, o),
            child: Text('${o.title}  ·  ${o.status}'),
          ),
      ],
    ),
  );
}

/// The three-way review of [a] and [b].
Future<void> reviewPair(
  BuildContext context,
  Car car,
  WishItem a,
  WishItem b,
) async {
  final st = StoreScope.of(context);
  final choice = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Are these the same work?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final w in [a, b])
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(w.title),
              subtitle: Text(_line(w)),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(c, 'both'),
          child: const Text('Different work'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(c, 'child'),
          child: const Text('One is part of the other'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, 'same'),
          child: const Text('Same work'),
        ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return;
  switch (choice) {
    case 'both':
      await st.keepBothWishes(car.id, a, b);
    case 'child':
      await _makeChild(context, car, a, b);
    case 'same':
      await _combine(context, car, a, b);
  }
}

Future<void> _makeChild(
  BuildContext context,
  Car car,
  WishItem a,
  WishItem b,
) async {
  final st = StoreScope.of(context);
  final wishes = st.wishOf(car.id);
  final pkg = await showDialog<WishItem>(
    context: context,
    builder: (c) => SimpleDialog(
      title: const Text('Which is the larger job (the package)?'),
      children: [
        for (final w in [a, b])
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, w),
            child: Text(w.title),
          ),
      ],
    ),
  );
  if (pkg == null || !context.mounted) return;
  final task = pkg.id == a.id ? b : a;
  if (pkg.parent.isNotEmpty ||
      (childrenOf(wishes)[task.id]?.isNotEmpty ?? false)) {
    return snack(
      context,
      'Packages have one level only: ${pkg.parent.isNotEmpty ? '${pkg.title} is itself a task of a package' : '${task.title} has tasks of its own'}.',
    );
  }
  st.setWishParent(car.id, task, pkg.id, name: pkg.title);
}

Future<void> _combine(
  BuildContext context,
  Car car,
  WishItem a,
  WishItem b,
) async {
  final st = StoreScope.of(context);
  var keep = a;
  final title = TextEditingController(text: a.title);
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: const Text('Keep which item?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RadioGroup<String>(
              groupValue: keep.id,
              onChanged: (v) => set(() {
                keep = v == a.id ? a : b;
                title.text = keep.title;
              }),
              child: Column(
                children: [
                  for (final w in [a, b])
                    RadioListTile<String>(
                      value: w.id,
                      contentPadding: EdgeInsets.zero,
                      title: Text(w.title),
                      subtitle: Text(_line(w)),
                    ),
                ],
              ),
            ),
            TextField(
              controller: title,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: 8),
            const Text(
              'The other item is kept as Merged, with a link. Its notes, '
              'budget line, Work done link and source move across. You can '
              'undo this.',
              style: TextStyle(color: PL.muted, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Combine'),
          ),
        ],
      ),
    ),
  );
  final name = title.text.trim();
  title.dispose();
  if (ok != true || !context.mounted) return;
  final drop = keep.id == a.id ? b : a;
  await st.combineWishes(
    car.id,
    keep,
    drop,
    title: name.isEmpty ? keep.title : name,
  );
}

/// Possible duplicates and merged items of one car.
class DuplicateReviewPage extends StatelessWidget {
  final String carId;
  const DuplicateReviewPage({super.key, required this.carId});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = st.car(carId);
    if (car == null) return const DeletedCarPage();
    final wishes = st.wishOf(car.id);
    final pairs = duplicateCandidates(wishes);
    final merged = wishes.where((w) => w.merged).toList();
    final budgets = {for (final b in st.budgetOf(car.id)) b.id: b.item};
    String nameOf(String id) =>
        wishes.where((w) => w.id == id).firstOrNull?.title ?? 'an item';
    return Scaffold(
      appBar: AppBar(title: Text('${car.title}: duplicate review')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const Text(
            'Items that share a budget line may be the same work recorded '
            'twice (for example from the budget and from an AI discussion). '
            'Look at each pair and choose. Similar names are never matched '
            'on their own.',
            style: TextStyle(color: PL.muted, fontSize: 12),
          ),
          const SectionTitle('To review'),
          if (pairs.isEmpty) const Text('Nothing to review.'),
          for (final p in pairs)
            Card(
              child: ListTile(
                title: Text('${p.a.title}  /  ${p.b.title}'),
                subtitle: Text('Budget line: ${budgets[p.budget] ?? '?'}'),
                trailing: TextButton(
                  onPressed: () => reviewPair(context, car, p.a, p.b),
                  child: const Text('Review'),
                ),
              ),
            ),
          if (merged.isNotEmpty) ...[
            const SectionTitle('Merged'),
            for (final w in merged)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(w.title),
                subtitle: Text(
                  'Merged into ${nameOf(w.mergedInto)}'
                  '${w.data['merged'] == null ? '' : ' on ${w.data['merged']}'}',
                ),
                onTap: () => openPage(context, WishEditor(car: car, item: w)),
                trailing: TextButton(
                  onPressed: () => undoCombineFlow(context, st, car.id, w),
                  child: const Text('Undo'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

String _fieldName(String f) => switch (f) {
  'title' => 'Title',
  'note' => 'Note',
  'status' => 'Status',
  'must' => 'Must do',
  'budget' => 'Budget line',
  'job' => 'Work done link',
  'also' => 'Combined from',
  'parent' => 'Package',
  'why' => 'Why',
  'parts' => 'Parts',
  'effort' => 'Effort (days)',
  _ => f,
};

String _show(Object? v) {
  if (v == null || (v is String && v.isEmpty)) return '(empty)';
  if (v is List) return '${v.length} entries';
  final t = '$v'.replaceAll('\n', ' ');
  return t.length > 80 ? '${t.substring(0, 80)}…' : t;
}

/// Undo of a combine with the owner in charge (audit ARC-03): refused with
/// the reason when it cannot be undone; fields of the survivor edited
/// since the combine are listed and keep their current value unless the
/// owner ticks them to go back.
/// Returns true when it was undone.
Future<bool> undoCombineFlow(
  BuildContext context,
  Store st,
  String car,
  WishItem drop,
) async {
  final keep = st.wishOf(car).where((w) => w.id == drop.mergedInto).firstOrNull;
  final plan = undoCombinePlan(drop, keep);
  if (!plan.ok) {
    snack(context, 'Cannot undo: ${plan.refused}');
    return false;
  }
  final revert = <String>{};
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, set) => AlertDialog(
        title: const Text('Undo this combine?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                plan.conflicts.isEmpty
                    ? 'Both items go back to how they were before it.'
                    : plan.legacy
                    ? 'Both items come back. This combine is older than the '
                          'edit check, so every field of “${keep!.title}” that '
                          'differs from before is listed. Tick the ones that '
                          'should go back; the others keep their value now.'
                    : 'Both items come back. These fields of “${keep!.title}” '
                          'were edited after the combine. They keep their '
                          'value now unless you tick them to go back.',
              ),
              for (final c in plan.conflicts)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: revert.contains(c.field),
                  onChanged: (v) => set(
                    () => v == true
                        ? revert.add(c.field)
                        : revert.remove(c.field),
                  ),
                  title: Text('${_fieldName(c.field)}: back to before'),
                  subtitle: Text(
                    'Now: ${_show(c.now)}\nBefore: ${_show(c.before)}',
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
            child: const Text('Undo'),
          ),
        ],
      ),
    ),
  );
  if (ok != true) return false;
  final (s, msg) = await st.undoCombine(car, plan, revert: revert);
  if (!context.mounted) return msg.isEmpty;
  snack(
    context,
    msg.isNotEmpty
        ? msg
        : s == SyncState.pending
        ? 'Undone on this device; syncs when online.'
        : 'Combine undone.',
  );
  return msg.isEmpty;
}
