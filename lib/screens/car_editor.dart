// Add or change a car: identity, status, sale, and the deposit interest its
// money is compared with.
import 'package:garage_money/garage_money.dart';
import 'package:material_ui/material_ui.dart';

import '../edit.dart';
import '../format.dart';
import '../models.dart';
import '../store.dart';
import '../widgets.dart';

class CarEditor extends StatefulWidget {
  final Car? car;
  const CarEditor({super.key, this.car});
  @override
  State<CarEditor> createState() => _CarEditorState();
}

class _CarEditorState extends State<CarEditor> {
  late final c = widget.car;
  late final name = TextEditingController(text: c?.name);
  late final make = TextEditingController(text: c?.make);
  late final model = TextEditingController(text: c?.model);
  late final year = TextEditingController(text: c?.year?.toString());
  late final plate = TextEditingController(text: c?.plate);
  late final vin = TextEditingController(text: c?.vin);
  late final color = TextEditingController(text: c?.color);
  late final notes = TextEditingController(text: c?.notes);
  late final projects = TextEditingController(text: c?.projects.join(', '));
  late final faiz = TextEditingController(text: _pct(c?.faiz ?? .4));
  late final stopaj = TextEditingController(text: _pct(c?.stopaj ?? .12));
  late final salePrice = TextEditingController(
    text: c?.saleTutar == null ? '' : amountText(c!.saleTutar, ''),
  );
  late CarStatus status = c?.status ?? CarStatus.garage;
  late String saleDate = c?.saleTarih ?? '';
  late String salePb = c?.salePb ?? 'TL';
  late String currency = c?.currency ?? 'USD';

  static String _pct(double v) =>
      (v * 100).toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');

  void _save() {
    final st = StoreScope.of(context);
    final f = parseNum(faiz.text), s = parseNum(stopaj.text);
    final price = parseAmt(salePrice.text);
    if (!(f >= 0) || !(s >= 0)) {
      return snack(context, 'Check the interest fields.');
    }
    if (price.err) return snack(context, 'Check the sale price.');
    if (name.text.trim().isEmpty && make.text.trim().isEmpty) {
      return snack(context, 'Give the car a name.');
    }
    final sold = status == CarStatus.sold;
    st.saveCar({
      'name': name.text,
      'make': make.text,
      'model': model.text,
      'year': int.tryParse(year.text.trim()),
      'plate': plate.text,
      'vin': vin.text,
      'color': color.text,
      'notes': notes.text,
      'status': status.key,
      'currency': currency,
      'faiz': f / 100,
      'stopaj': s / 100,
      'projects': [
        for (final p in projects.text.split(','))
          if (p.trim().isNotEmpty) p.trim(),
      ],
      'saleTarih': sold ? saleDate : null,
      'saleTutar': sold ? price.v : null,
      'salePb': sold ? salePb : null,
    }, id: c?.id);
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final st = StoreScope.of(context);
    final n = st.costsOf(c!.id).length;
    if (!await confirm(
      context,
      'Delete ${c!.title}?',
      'This deletes the car with its $n cost(s) and budget lines. '
          'It cannot be undone.',
    )) {
      return;
    }
    await st.deleteCar(c!.id);
    if (mounted) {
      Navigator.of(context)
        ..pop()
        ..pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget field(
      TextEditingController ctl,
      String label, {
      TextInputType? kb,
      String? suffix,
      String? help,
      int lines = 1,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: ctl,
        keyboardType: kb,
        maxLines: lines,
        minLines: 1,
        decoration: InputDecoration(
          labelText: label,
          suffixText: suffix,
          helperText: help,
        ),
      ),
    );
    const dec = TextInputType.numberWithOptions(decimal: true);
    return Scaffold(
      appBar: AppBar(
        title: Text(c == null ? 'Add car' : 'Edit car'),
        actions: [
          if (c != null)
            IconButton(
              tooltip: 'Delete car',
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
          TextButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          field(name, 'Name', help: 'e.g. Mustang II Ghia'),
          Row(
            children: [
              Expanded(child: field(make, 'Make')),
              const SizedBox(width: 12),
              Expanded(child: field(model, 'Model')),
              const SizedBox(width: 12),
              SizedBox(
                width: 90,
                child: field(year, 'Year', kb: TextInputType.number),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(child: field(plate, 'Plate')),
              const SizedBox(width: 12),
              Expanded(child: field(color, 'Colour')),
            ],
          ),
          field(vin, 'VIN / chassis no'),
          const SizedBox(height: 4),
          SegmentedButton<CarStatus>(
            segments: [
              for (final s in CarStatus.values)
                ButtonSegment(value: s, label: Text(s.label)),
            ],
            selected: {status},
            onSelectionChanged: (v) => setState(() => status = v.first),
          ),
          if (status == CarStatus.sold) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.event),
                  label: Text(saleDate.isEmpty ? 'Sale date' : fmtD(saleDate)),
                  onPressed: () async {
                    final p = await showDatePicker(
                      context: context,
                      initialDate:
                          DateTime.tryParse(saleDate) ?? DateTime.now(),
                      firstDate: DateTime(1990),
                      lastDate: DateTime.now().add(const Duration(days: 30)),
                    );
                    if (p != null) setState(() => saleDate = todayStr(p));
                  },
                ),
                const SizedBox(width: 12),
                Expanded(child: field(salePrice, 'Sold for', kb: dec)),
                const SizedBox(width: 8),
                DropdownButton<String>(
                  value: salePb,
                  items: [
                    for (final p in currencies)
                      DropdownMenuItem(value: p, child: Text(p)),
                  ],
                  onChanged: (v) => setState(() => salePb = v!),
                ),
              ],
            ),
            const Text(
              'Deposit interest stops at the sale date.',
              style: TextStyle(fontSize: 12),
            ),
          ],
          const SizedBox(height: 20),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Show this car\'s costs in',
                  style: TextStyle(fontSize: 15),
                ),
              ),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'USD', label: Text('USD')),
                  ButtonSegment(value: 'EUR', label: Text('EUR')),
                ],
                selected: {currency},
                onSelectionChanged: (v) => setState(() => currency = v.first),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.only(top: 4, bottom: 16),
            child: Text(
              'Each payment is converted at the rate of the day it was paid.',
              style: TextStyle(fontSize: 12),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: field(
                  faiz,
                  'Deposit interest / year',
                  kb: dec,
                  suffix: '%',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: field(stopaj, 'Stopaj', kb: dec, suffix: '%'),
              ),
            ],
          ),
          field(
            projects,
            'Projects',
            help: 'Tags that group costs, comma separated, e.g. V8',
          ),
          field(notes, 'Notes', lines: 4),
        ],
      ),
    );
  }
}
