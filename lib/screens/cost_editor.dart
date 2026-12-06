// Add or change a cost, and add or change a budget line.
import 'package:garage_money/garage_money.dart';
import 'package:material_ui/material_ui.dart';

import '../calc.dart';
import '../edit.dart';
import '../format.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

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

  void _save() {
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
    st.saveCost(widget.car.id, data, id: c?.id);
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    if (!await confirm(context, 'Delete this cost?', c!.item)) return;
    if (!mounted) return;
    StoreScope.of(context).deleteCost(widget.car.id, c!.id);
    Navigator.pop(context);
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
                '${usd2(v.usd)} · ${eur(v.eur)} · ${tl(v.tl)} at that day\'s rate; '
                '${tl(v.interest)} deposit interest over ${v.days} days',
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
          const SizedBox(height: 12),
          TextField(
            controller: note,
            minLines: 1,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'Note'),
          ),
          if (c?.src == 'xlsx')
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                'Imported from Excel (row ${c!.row}). Importing the file again '
                'replaces this row with the file\'s version.',
                style: const TextStyle(color: PL.muted, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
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

  void _save() {
    final a = parseAmt(amount.text), s = parseAmt(manual.text);
    if (a.err || s.err) return snack(context, 'Check the amounts.');
    if (item.text.trim().isEmpty) {
      return snack(context, 'Name the budget line.');
    }
    StoreScope.of(context).saveBudget(widget.car.id, {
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

  Future<void> _delete() async {
    if (!await confirm(context, 'Delete this budget line?', b!.item)) return;
    if (!mounted) return;
    StoreScope.of(context).deleteBudget(widget.car.id, b!.id);
    Navigator.pop(context);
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
                  decoration: const InputDecoration(
                    labelText: 'Planned amount',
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
          TextField(
            controller: project,
            decoration: const InputDecoration(
              labelText: 'Project tag (optional)',
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Cancelled'),
            subtitle: const Text('Kept for the record, left out of the plan'),
            value: cancelled,
            onChanged: (v) => setState(() => cancelled = v),
          ),
          TextField(
            controller: note,
            minLines: 1,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'Note'),
          ),
          if (linked.isNotEmpty) ...[
            const SectionTitle('Linked costs'),
            for (final c in linked)
              ListTile(
                dense: true,
                title: Text(c.item),
                subtitle: Text(fmtD(c.tarih)),
                trailing: Text(amt(c.tutar, c.pb)),
              ),
          ],
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text(
              'Link a cost to this line from the cost itself.',
              style: TextStyle(color: PL.muted, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
