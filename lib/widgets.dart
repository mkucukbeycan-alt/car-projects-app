import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'store.dart';
import 'theme.dart';

/// Pushes [page] with the store available to it.
Future<T?> openPage<T>(BuildContext context, Widget page) {
  final st = StoreScope.of(context);
  return Navigator.of(context).push<T>(
    MaterialPageRoute(
      builder: (_) => StoreScope(store: st, child: page),
    ),
  );
}

void snack(BuildContext context, String t) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

Future<bool> confirm(
  BuildContext context,
  String title,
  String body, {
  String ok = 'Delete',
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(ok),
          ),
        ],
      ),
    ) ==
    true;

Color statusColor(CarStatus s) => switch (s) {
  CarStatus.garage => PL.green,
  CarStatus.forSale => PL.yellow,
  CarStatus.sold => PL.muted,
};

Color typeColor(CostType t) => switch (t) {
  CostType.maintenance => PL.blue,
  CostType.restoration => PL.red,
  CostType.purchase => PL.purple,
};

class Pill extends StatelessWidget {
  final String text;
  final Color color;
  const Pill(this.text, this.color, {super.key});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .15),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color.withValues(alpha: .5)),
    ),
    child: Text(text, style: TextStyle(fontSize: 11, color: color)),
  );
}

/// A big number with a small label under it.
class Stat extends StatelessWidget {
  final String value;
  final String label;
  final Color color;
  final double size;
  const Stat(
    this.value,
    this.label, {
    super.key,
    this.color = PL.text,
    this.size = 26,
  });
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(value, style: PL.display(size, color: color)),
      const SizedBox(height: 2),
      Text(label, style: const TextStyle(fontSize: 11, color: PL.muted)),
    ],
  );
}

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
    child: Row(
      children: [
        Container(width: 4, height: 18, color: PL.red),
        const SizedBox(width: 8),
        Expanded(child: Text(text.toUpperCase(), style: PL.heading(18))),
        ?trailing,
      ],
    ),
  );
}

/// A text field with the spacing the forms use.
Widget tf(
  TextEditingController c,
  String label, {
  String? help,
  TextInputType? kb,
  int lines = 1,
  bool autofocus = false,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 12),
  child: TextField(
    controller: c,
    keyboardType: kb,
    minLines: 1,
    maxLines: lines,
    autofocus: autofocus,
    decoration: InputDecoration(labelText: label, helperText: help),
  ),
);

const decimalKb = TextInputType.numberWithOptions(decimal: true);

/// Date picker that returns YYYY-MM-DD, or null when cancelled.
Future<String?> pickDate(BuildContext context, String current) async {
  final p = await showDatePicker(
    context: context,
    initialDate: DateTime.tryParse(current) ?? DateTime.now(),
    firstDate: DateTime(1970),
    lastDate: DateTime.now().add(const Duration(days: 3650)),
  );
  if (p == null) return null;
  return '${p.year}-${p.month.toString().padLeft(2, '0')}-${p.day.toString().padLeft(2, '0')}';
}

/// Asks which car, unless there is only one. Null when cancelled.
Future<Car?> pickCar(
  BuildContext context,
  Store st, {
  String title = 'Which car?',
}) async {
  final cars = st.cars.where((c) => c.status != CarStatus.sold).toList();
  if (cars.isEmpty) return null;
  if (cars.length == 1) return cars.first;
  return showDialog<Car>(
    context: context,
    builder: (d) => SimpleDialog(
      title: Text(title),
      children: [
        for (final c in cars)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(d, c),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(c.title, style: const TextStyle(fontSize: 16)),
            ),
          ),
      ],
    ),
  );
}

/// An empty-list message.
class Empty extends StatelessWidget {
  final String text;
  const Empty(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(32),
    child: Center(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(color: PL.muted),
      ),
    ),
  );
}

/// A choice from a short list, as chips.
class ChoiceRow extends StatelessWidget {
  final List<String> options;
  final String value;
  final ValueChanged<String> onChanged;
  const ChoiceRow(this.options, this.value, this.onChanged, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final o in options)
          ChoiceChip(
            label: Text(o),
            selected: o == value,
            onSelected: (_) => onChanged(o),
          ),
      ],
    ),
  );
}
