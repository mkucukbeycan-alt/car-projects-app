// Add or change a cost, and add or change a budget line.
import 'package:garage_money/garage_money.dart';
import 'package:material_ui/material_ui.dart';

import '../allocation.dart';
import '../calc.dart';
import '../edit.dart';
import '../format.dart';
import '../inventory.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'inventory.dart' show ItemTile, createPartsFromPurchase, shelfPreset;
import 'workshop.dart' show ShelfEditor;

/// What uses cost [c] of [car], in words: Work done, wishlist items, parts
/// and shelf items made from it. While any does, the cost is not deleted.
List<String> costUsers(Store st, String car, Cost c) {
  bool uses(Map<String, dynamic> data) => ((data['lines'] as List?) ?? const [])
      .whereType<Map>()
      .any((l) => (l['costIds'] as List?)?.contains(c.id) ?? false);
  return [
    for (final j in st.jobsOf(car))
      if (uses(j.data)) 'Work done: ${j.title}',
    for (final w in st.wishOf(car))
      if (uses(w.data)) 'Wishlist: ${w.title}',
    for (final i in st.items)
      if (i.costCar == car && i.cost == c.id) 'Part: ${i.name}',
    for (final x in st.shelf)
      if (x.costCar == car && x.cost == c.id) 'Shelf: ${x.name}',
  ];
}

class CostEditor extends StatefulWidget {
  final Car car;
  final Cost? cost;
  final CostType? preset;
  final String project;
  const CostEditor({
    super.key,
    required this.car,
    this.cost,
    this.preset,
    this.project = '',
  });
  @override
  State<CostEditor> createState() => _CostEditorState();
}

class _CostEditorState extends State<CostEditor> {
  late final c = widget.cost;
  late final item = TextEditingController(text: c?.item);
  late final amount = TextEditingController(
    text: c == null ? '' : amountText(c!.tutar, c!.tutarF),
  );
  late final note = TextEditingController(text: c?.note);
  late final project = TextEditingController(
    text: c?.project ?? widget.project,
  );
  late String pb = c?.pb ?? 'TL';
  late String date = c?.tarih ?? todayStr();
  late CostType type = c?.type ?? widget.preset ?? CostType.restoration;
  late bool typeTouched = c != null || widget.preset != null;
  late String budget = c?.budget ?? '';

  @override
  void initState() {
    super.initState();
    item.addListener(() {
      if (typeTouched) return;
      final g = guessType(item.text);
      setState(() => type = g ?? CostType.restoration);
    });
    amount.addListener(() => setState(() {}));
  }

  Future<void> _save() async {
    final st = StoreScope.of(context);
    final a = parseAmt(amount.text);
    if (a.err || a.v == null) return snack(context, 'Enter the amount.');
    if (item.text.trim().isEmpty) return snack(context, 'Describe the cost.');
    final data = <String, dynamic>{
      'item': item.text,
      'tutar': a.v,
      'tutarF': a.f,
      'pb': pb,
      'tarih': date,
      'type': type.key,
      'project': project.text,
      'budget': budget,
      'note': note.text,
      // Keep where an imported row came from, so a re-import updates it.
      if (c != null && c!.src.isNotEmpty) ...{
        'src': c!.src,
        'no': c!.no,
        'row': c!.row,
      },
    };
    final r = await st.saveCostChecked(widget.car.id, data, id: c?.id);
    if (!mounted || !linkSaved(context, r)) return;
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final by = costUsers(StoreScope.of(context), widget.car.id, c!);
    if (by.isNotEmpty) {
      await showDialog<void>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('This cost is in use'),
          content: SingleChildScrollView(
            child: Text(
              'It was not deleted, because totals would silently drop. '
              'Take it off here first:\n\n${by.map((x) => '• $x').join('\n')}',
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
      return;
    }
    if (!await confirm(context, 'Delete this cost?', c!.item)) return;
    if (!mounted) return;
    StoreScope.of(context).deleteCost(widget.car.id, c!.id);
    Navigator.pop(context);
  }

  /// The Work done records that use this cost, with what each takes (R3).
  /// Links only: the cost itself is counted once, here in the ledger.
  List<Widget> _usedIn(BuildContext context) {
    if (c == null) return const [];
    final st = StoreScope.of(context);
    final whole = (c!.tutar ?? 0).toDouble();
    final uses = usesOf(c!.id, whole, st.jobsOf(widget.car.id));
    if (uses.isEmpty) return const [];
    var taken = 0.0;
    for (final (_, v) in uses) {
      taken += v;
    }
    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Used in Work done',
                style: TextStyle(color: PL.muted),
              ),
              for (final (j, v) in uses)
                Text(
                  '${j.title} · ${j.tarih.isEmpty ? 'date not known' : fmtD(j.tarih)}'
                  '${cents(v) == cents(whole) ? '' : ' · ${amt(v, c!.pb)}'}',
                ),
              if (!fits(whole, 0, taken))
                Text(
                  'Shared out ${amt(taken, c!.pb)}: more than the cost. '
                  'Correct the shares in the Work done records.',
                  style: const TextStyle(color: PL.red),
                )
              else if (cents(taken) < cents(whole))
                Text(
                  '${amt(leftOf(whole, taken), c!.pb)} not used by any job',
                  style: const TextStyle(color: PL.muted, fontSize: 12),
                ),
            ],
          ),
        ),
      ),
    ];
  }

  @override
  void dispose() {
    item.dispose();
    amount.dispose();
    note.dispose();
    project.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final m = st.money;
    final a = parseAmt(amount.text);
    final v = a.v == null
        ? null
        : m.value(date, a.v!, pb, settingsOf(widget.car));
    final budgets = st
        .budgetOf(widget.car.id)
        .where((b) => !b.cancelled || b.id == budget);
    final projects = {
      ...widget.car.projects,
      ...st.costsOf(widget.car.id).map((x) => x.project),
    }..remove('');
    return Scaffold(
      appBar: AppBar(
        title: Text(c == null ? 'Add cost' : 'Edit cost'),
        actions: [
          if (c != null)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
          TextButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ..._usedIn(context),
          TextField(
            controller: item,
            autofocus: c == null,
            decoration: const InputDecoration(labelText: 'What was it'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: amount,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Amount',
                    helperText: 'A formula works too: 6.15*1.0635',
                    errorText: a.err ? 'Not a number' : null,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              SegmentedButton<String>(
                segments: [
                  for (final p in currencies)
                    ButtonSegment(value: p, label: Text(p)),
                ],
                selected: {pb},
                onSelectionChanged: (x) => setState(() => pb = x.first),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.event),
              label: Text('Paid on ${fmtD(date)}'),
              onPressed: () async {
                final p = await showDatePicker(
                  context: context,
                  initialDate: DateTime.tryParse(date) ?? DateTime.now(),
                  firstDate: DateTime(1990),
                  lastDate: DateTime.now().add(const Duration(days: 365)),
                );
                if (p != null) setState(() => date = todayStr(p));
              },
            ),
          ),
          if (v != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '${usd2(v.usd)} · ${eur(v.eur)} · ${tl(v.tl)} at that day\'s rate. '
                'Deposit interest over ${v.days} days: ${tl(v.interest)}'
                '${v.interestUsd > 0 ? ' · ${usd2(v.interestUsd)}' : ''}'
                '${v.interestEur > 0 ? ' · €${nf(v.interestEur, 2)}' : ''}',
                style: const TextStyle(color: PL.muted, fontSize: 12),
              ),
            ),
          const SizedBox(height: 18),
          SegmentedButton<CostType>(
            segments: [
              for (final t in CostType.values)
                ButtonSegment(value: t, label: Text(t.label)),
            ],
            selected: {type},
            onSelectionChanged: (x) => setState(() {
              type = x.first;
              typeTouched = true;
            }),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'By the reason for the job: a worn or failed part replaced like '
              'for like is maintenance; restoring or improving the car is '
              'restoration & upgrade.',
              style: TextStyle(color: PL.muted, fontSize: 12),
            ),
          ),
          const SizedBox(height: 16),
          // Simple by default (owner 2026-12-08): buying asks for nothing
          // more; the tag and the budget line wait under "More".
          if (StoreScope.of(context).showAll) ...[
            TextField(
              controller: project,
              decoration: const InputDecoration(
                labelText: 'Project tag (optional)',
                helperText: 'Groups costs, e.g. V8',
              ),
            ),
            if (projects.isNotEmpty)
              Wrap(
                spacing: 6,
                children: [
                  for (final p in projects)
                    ActionChip(
                      label: Text(p),
                      onPressed: () => setState(() => project.text = p),
                    ),
                ],
              ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: budget,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Counts against budget line',
              ),
              items: [
                const DropdownMenuItem(value: '', child: Text('None')),
                for (final b in budgets)
                  DropdownMenuItem(
                    value: b.id,
                    child: Text(b.item, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (x) => setState(() => budget = x ?? ''),
            ),
          ] else
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              initiallyExpanded: project.text.isNotEmpty || budget.isNotEmpty,
              title: const Text('More (optional, for later)'),
              subtitle: const Text('Project tag, budget line'),
              children: [
                TextField(
                  controller: project,
                  decoration: const InputDecoration(
                    labelText: 'Project tag (optional)',
                    helperText: 'Groups costs, e.g. V8',
                  ),
                ),
                if (projects.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final p in projects)
                        ActionChip(
                          label: Text(p),
                          onPressed: () => setState(() => project.text = p),
                        ),
                    ],
                  ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: budget,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Counts against budget line',
                  ),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('None')),
                    for (final b in budgets)
                      DropdownMenuItem(
                        value: b.id,
                        child: Text(b.item, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (x) => setState(() => budget = x ?? ''),
                ),
              ],
            ),
          const SizedBox(height: 12),
          TextField(
            controller: note,
            minLines: 1,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'Note'),
          ),
          if (c != null) ..._parts(context, widget.car, c!),
          if (c?.src == 'xlsx')
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                'Imported from Excel (row ${c!.row}). Importing the file again '
                'shows any differences first; changes made here are kept.',
                style: const TextStyle(color: PL.muted, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}

/// The physical parts a purchase became (ADR-1), and the "not a part"
/// flag. Neither changes any amount or total.
List<Widget> _parts(BuildContext context, Car car, Cost c) {
  final st = StoreScope.of(context);
  if (c.type == CostType.purchase) return const [];
  final cur = st.costsOf(car.id).where((y) => y.id == c.id).firstOrNull ?? c;
  final linked = itemsByPurchase(st.items)[purchaseKey(car.id, c.id)] ?? [];
  return [
    const SectionTitle('Physical parts'),
    for (final i in linked) ItemTile(i),
    for (final x in st.shelf.where(
      (x) => x.costCar == car.id && x.cost == c.id,
    ))
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.shelves),
        title: Text(x.name),
        subtitle: Text('On the shelf · ${x.kind}'),
        onTap: () => openPage(context, ShelfEditor(item: x)),
      ),
    if (linked.isEmpty && cur.inv.isEmpty)
      Wrap(
        spacing: 8,
        children: [
          OutlinedButton.icon(
            icon: const Icon(Icons.add_box_outlined),
            label: const Text('Make parts from this purchase'),
            onPressed: () => createPartsFromPurchase(context, car.id, cur),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.shelves),
            label: const Text('Put on the shelf'),
            onPressed: () => openPage(
              context,
              ShelfEditor(preset: shelfPreset(car.id, cur)),
            ),
          ),
        ],
      ),
    if (linked.isEmpty && cur.inv != 'shelf')
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Not a part (labour, shipping, service)'),
        subtitle: const Text('Leaves it out of "Purchases not linked"'),
        value: cur.inv == 'none',
        onChanged: (on) => st.setCostInv(car.id, c.id, on ? 'none' : ''),
      ),
  ];
}

class BudgetEditor extends StatefulWidget {
  final Car car;
  final Budget? budget;
  const BudgetEditor({super.key, required this.car, this.budget});
  @override
  State<BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends State<BudgetEditor> {
  late final b = widget.budget;
  late final item = TextEditingController(text: b?.item);
  late final amount = TextEditingController(
    text: b == null ? '' : amountText(b!.tutar, b!.cancelled ? '' : b!.tutarF),
  );
  late final manual = TextEditingController(
    text: b?.spentManual == null ? '' : amountText(b!.spentManual, ''),
  );
  late final project = TextEditingController(text: b?.project);
  late final note = TextEditingController(text: b?.note);
  late String pb = b?.pb ?? 'TL';
  late bool cancelled = b?.cancelled ?? false;
  late bool agreed = b?.agreed ?? false;
  late final who = TextEditingController(text: b?.who);
  late final steps = [
    for (final m in b?.steps ?? const <Milestone>[]) _StepCtl(m),
  ];

  void _save() {
    final a = parseAmt(amount.text), s = parseAmt(manual.text);
    if (a.err || s.err) return snack(context, 'Check the amounts.');
    if (item.text.trim().isEmpty) {
      return snack(context, 'Name the budget line.');
    }
    final ms = <Map<String, dynamic>>[];
    for (final x in steps) {
      if (x.name.text.trim().isEmpty) continue;
      final v = parseAmt(x.amount.text);
      if (v.err) return snack(context, 'Check the amount of "${x.name.text}".');
      ms.add(
        Milestone({'name': x.name.text.trim(), 'tutar': v.v, 'done': x.done})
            .toMap(),
      );
    }
    StoreScope.of(context).saveBudget(widget.car.id, {
      if (agreed) 'agreed': true,
      if (agreed) 'who': who.text,
      if (agreed && ms.isNotEmpty) 'steps': ms,
      'item': item.text,
      'tutar': a.v,
      'tutarF': a.f,
      'pb': pb,
      if (cancelled) 'cancelled': true,
      'spentManual': s.v,
      'project': project.text,
      'note': note.text,
      if (b != null && b!.src.isNotEmpty) ...{'src': b!.src, 'no': b!.no},
    }, id: b?.id);
    Navigator.pop(context);
  }

  String _paidText(Store st) {
    final l = budgetLine(b!, st.costsOf(widget.car.id), st.money);
    final planned = parseAmt(amount.text).v ?? 0;
    final left = planned - l.spent;
    return 'Paid ${amt(l.spent, pb)}'
        '${planned > 0 ? ' of ${amt(planned, pb)} · ${left >= 0 ? 'still owed ${amt(left, pb)}' : 'over by ${amt(-left, pb)}'}' : ''}';
  }

  /// Ticks costs of this car to count against this line.
  Future<void> _link(Store st) async {
    final costs = st
        .costsOf(widget.car.id)
        .where((c) => c.budget != b!.id && c.type != CostType.purchase)
        .toList();
    final picked = <String>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Link payments'),
          content: SizedBox(
            width: 420,
            height: 420,
            child: ListView(
              children: [
                for (final c in costs)
                  CheckboxListTile(
                    dense: true,
                    value: picked.contains(c.id),
                    onChanged: (v) => set(
                      () => v == true ? picked.add(c.id) : picked.remove(c.id),
                    ),
                    title: Text(c.item),
                    subtitle: Text(
                      '${fmtD(c.tarih)} · ${amt(c.tutar, c.pb)}'
                      '${c.budget.isEmpty ? '' : ' · on another line'}',
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Link'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final refused = <String>[];
    for (final id in picked) {
      final r = await st.linkCostChecked(widget.car.id, id, b!.id);
      if (!r.ok) refused.add(r.message);
    }
    if (!mounted) return;
    if (refused.isNotEmpty) snack(context, refused.first);
    setState(() {});
  }

  Future<void> _delete() async {
    if (!await confirm(context, 'Delete this budget line?', b!.item)) return;
    if (!mounted) return;
    StoreScope.of(context).deleteBudget(widget.car.id, b!.id);
    Navigator.pop(context);
  }

  @override
  void dispose() {
    item.dispose();
    amount.dispose();
    manual.dispose();
    project.dispose();
    note.dispose();
    who.dispose();
    for (final x in steps) {
      x.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final linked = b == null
        ? const <Cost>[]
        : st.costsOf(widget.car.id).where((c) => c.budget == b!.id).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(b == null ? 'Add budget line' : 'Edit budget line'),
        actions: [
          if (b != null)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
          TextButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: item,
            decoration: const InputDecoration(labelText: 'Job or part'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: amount,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: agreed ? 'Agreed price' : 'Planned amount',
                    helperText: 'Leave empty for an idea not priced yet',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              SegmentedButton<String>(
                segments: [
                  for (final p in currencies)
                    ButtonSegment(value: p, label: Text(p)),
                ],
                selected: {pb},
                onSelectionChanged: (x) => setState(() => pb = x.first),
              ),
            ],
          ),
          // Simple by default (owner 2026-12-08): a Bütçe line.
          if (st.showAll || agreed)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Agreed price'),
              subtitle: const Text(
                'A fixed price with a shop or mechanic, paid in advances',
              ),
              value: agreed,
              onChanged: (v) => setState(() => agreed = v),
            ),
          if (agreed) ...[
            tf(who, 'Agreed with', help: 'e.g. BRC'),
            SectionTitle(
              'Milestones (optional)',
              trailing: TextButton.icon(
                icon: const Icon(Icons.add),
                label: const Text('Add'),
                onPressed: () => setState(() => steps.add(_StepCtl())),
              ),
            ),
            for (final x in steps)
              Row(
                children: [
                  Checkbox(
                    value: x.done,
                    onChanged: (v) => setState(() => x.done = v ?? false),
                  ),
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: x.name,
                      decoration: const InputDecoration(
                        labelText: 'Step, e.g. primer',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: x.amount,
                      keyboardType: decimalKb,
                      decoration: InputDecoration(labelText: 'Due ($pb)'),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() => steps.remove(x)),
                  ),
                ],
              ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: manual,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Spent, typed by hand (optional)',
              helperText: 'Added to the costs linked below',
            ),
          ),
          const SizedBox(height: 12),
          if (st.showAll || project.text.isNotEmpty)
            TextField(
              controller: project,
              decoration: const InputDecoration(
                labelText: 'Project tag (optional)',
              ),
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Not counted (×0)'),
            subtitle: const Text(
              'Kept for the record, left out of the totals, like ×0 in '
              'Bütçe',
            ),
            value: cancelled,
            onChanged: (v) => setState(() => cancelled = v),
          ),
          TextField(
            controller: note,
            minLines: 1,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'Note'),
          ),
          if (b != null) ...[
            SectionTitle(
              agreed ? 'Payments' : 'Linked costs',
              trailing: TextButton.icon(
                icon: const Icon(Icons.link),
                label: const Text('Link'),
                onPressed: () => _link(st),
              ),
            ),
            if (b != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  _paidText(st),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            for (final c in linked)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(c.item),
                subtitle: Text(fmtD(c.tarih)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(amt(c.tutar, c.pb)),
                    IconButton(
                      tooltip: 'Unlink',
                      icon: const Icon(Icons.link_off, size: 18),
                      onPressed: () {
                        st.linkCost(widget.car.id, c.id, '');
                        setState(() {});
                      },
                    ),
                  ],
                ),
              ),
          ],
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text(
              'Each payment counts at the rate of its own date, in the '
              'line\'s currency.',
              style: TextStyle(color: PL.muted, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepCtl {
  final TextEditingController name;
  final TextEditingController amount;
  bool done;
  _StepCtl([Milestone? m])
    : name = TextEditingController(text: m?.name),
      amount = TextEditingController(text: amountText(m?.tutar, '')),
      done = m?.done ?? false;

  void dispose() {
    name.dispose();
    amount.dispose();
  }
}
