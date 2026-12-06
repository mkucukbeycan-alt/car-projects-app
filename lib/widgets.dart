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
