import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'hdate.dart';
import 'models.dart';
import 'store.dart';
import 'systems.dart';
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

/// Shows why a save that adds a link was refused (strict offline linking,
/// v0.22.2) and returns false then: the editor stays open, so nothing the
/// owner typed is lost. True when saved or sent.
bool linkSaved(BuildContext context, LinkSave r) {
  if (!r.ok) {
    snack(context, r.message);
    return false;
  }
  if (r.pending) {
    snack(context, 'Sent; the server has not confirmed it yet.');
  }
  return true;
}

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

/// Disposes the controllers of a dialog that has just closed (audit
/// AUD-18-05). Waits for the closing animation, which still draws the
/// fields, so nothing uses a disposed controller.
void disposeAfterDialog(List<ChangeNotifier> controllers) {
  Future<void>.delayed(const Duration(seconds: 1), () {
    for (final c in controllers) {
      c.dispose();
    }
  });
}

/// Date of a past event, as exact as it is known: a day, a month, a year,
/// or unknown (''). Null when cancelled. Not for money: costs and payments
/// keep [pickDate].
Future<String?> pickHistDate(
  BuildContext context,
  String current, {
  String title = 'When?',
  // Offered first when given: reads the date from somewhere (a photo's
  // file); its result is returned as it is (null = nothing found).
  (String, Future<String?> Function())? auto,
}) async {
  final today = DateTime.now();
  final t =
      '${today.year}-${today.month.toString().padLeft(2, '0')}-'
      '${today.day.toString().padLeft(2, '0')}';
  final pick = await showDialog<String>(
    context: context,
    builder: (d) => SimpleDialog(
      title: Text(title),
      children: [
        if (auto != null)
          SimpleDialogOption(
            key: const ValueKey('hist-date-auto'),
            onPressed: () => Navigator.pop(d, 'auto'),
            child: Text(auto.$1),
          ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(d, 'today'),
          child: Text('Today (${fmtD(t)})'),
        ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(d, 'day'),
          child: const Text('Exact day…'),
        ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(d, 'month'),
          child: const Text('Month and year only…'),
        ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(d, 'year'),
          child: const Text('Year only…'),
        ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(d, 'unknown'),
          child: const Text('Not known'),
        ),
      ],
    ),
  );
  if (pick == null || !context.mounted) return null;
  switch (pick) {
    case 'auto':
      return auto!.$2();
    case 'today':
      return t;
    case 'unknown':
      return '';
    case 'day':
      return pickDate(
        context,
        precisionOf(current) == DatePrecision.day ? current : '',
      );
  }
  final p = precisionOf(current);
  var year = p == DatePrecision.unknown
      ? today.year
      : int.parse(current.substring(0, 4));
  var month = p == DatePrecision.month || p == DatePrecision.day
      ? int.parse(current.substring(5, 7))
      : today.month;
  final yc = TextEditingController(text: '$year');
  final out = await showDialog<String>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, set) => AlertDialog(
        title: Text(pick == 'month' ? 'Month and year' : 'Year'),
        content: Row(
          children: [
            if (pick == 'month') ...[
              DropdownButton<int>(
                value: month,
                items: [
                  for (var m = 1; m <= 12; m++)
                    DropdownMenuItem(
                      value: m,
                      child: Text(
                        fmtMonth('2000-${m.toString().padLeft(2, '0')}')
                            .split(' ')
                            .first,
                      ),
                    ),
                ],
                onChanged: (v) => set(() => month = v ?? month),
              ),
              const SizedBox(width: 12),
            ],
            SizedBox(
              width: 90,
              child: TextField(
                controller: yc,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Year'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              final y = int.tryParse(yc.text.trim());
              if (y == null || y < 1900 || y > today.year + 10) return;
              year = y;
              Navigator.pop(
                d,
                pick == 'month'
                    ? '$year-${month.toString().padLeft(2, '0')}'
                    : '$year',
              );
            },
            child: const Text('OK'),
          ),
        ],
      ),
    ),
  );
  disposeAfterDialog([yc]);
  return out;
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
  final Map<String, String> labels; // shown text for a value, if different
  const ChoiceRow(
    this.options,
    this.value,
    this.onChanged, {
    super.key,
    this.labels = const {},
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final o in options)
          ChoiceChip(
            label: Text(labels[o] ?? o),
            selected: o == value,
            onSelected: (_) => onChanged(o),
          ),
      ],
    ),
  );
}

/// True when every word of [query] is found in one of [fields].
bool matchesQuery(String query, Iterable<String> fields) {
  final words = query.toLowerCase().split(RegExp(r'\s+'))
    ..removeWhere((w) => w.isEmpty);
  if (words.isEmpty) return true;
  final hay = fields.join(' ').toLowerCase();
  return words.every(hay.contains);
}

/// A list screen with a search box and filter chips on top. [builder]
/// gets the words typed and the chip picked ('' = all) and returns the
/// scrolling list below.
class Searchable extends StatefulWidget {
  final String hint;
  final List<String> chips;
  final Widget Function(String query, String chip) builder;
  final String chip; // chip picked when it opens ('' = All)
  final String Function(String chip)? chipLabel; // shown text; default chip
  const Searchable({
    super.key,
    required this.hint,
    this.chips = const [],
    required this.builder,
    this.chip = '',
    this.chipLabel,
  });
  @override
  State<Searchable> createState() => _SearchableState();
}

class _SearchableState extends State<Searchable> {
  final ctl = TextEditingController();
  late String chip = widget.chips.contains(widget.chip) ? widget.chip : '';

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: TextField(
          controller: ctl,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.search, size: 20),
            hintText: widget.hint,
            suffixIcon: ctl.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(ctl.clear),
                  ),
          ),
        ),
      ),
      if (widget.chips.isNotEmpty)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              for (final c in ['', ...widget.chips])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(
                      c.isEmpty ? 'All' : (widget.chipLabel?.call(c) ?? c),
                    ),
                    selected: chip == c,
                    onSelected: (_) => setState(() => chip = c),
                  ),
                ),
            ],
          ),
        ),
      Expanded(child: widget.builder(ctl.text, chip)),
    ],
  );
}

/// "Also in": the other systems a record belongs to, besides [main].
class AlsoInSystems extends StatelessWidget {
  final String main;
  final Set<String> also;
  final VoidCallback onChanged;
  const AlsoInSystems({
    super.key,
    required this.main,
    required this.also,
    required this.onChanged,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Text('Also in', style: TextStyle(color: PL.muted)),
        for (final s in systems)
          if (s != main)
            FilterChip(
              visualDensity: VisualDensity.compact,
              label: Text(s),
              selected: also.contains(s),
              onSelected: (v) {
                v ? also.add(s) : also.remove(s);
                onChanged();
              },
            ),
      ],
    ),
  );
}

/// The extra systems to save, without the main one.
List<String> alsoToSave(Set<String> also, String main) => [
  for (final s in systems)
    if (s != main && also.contains(s)) s,
];

/// Shown by any car screen whose car no longer exists (audit S2-U2).
class DeletedCarPage extends StatelessWidget {
  const DeletedCarPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: const Center(child: Text('This car was deleted.')),
  );
}

/// One line of text in a dialog; null when cancelled.
Future<String?> askText(BuildContext context, String label, String initial) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      content: TextField(
        controller: c,
        autofocus: true,
        decoration: InputDecoration(labelText: label),
        onSubmitted: (v) => Navigator.pop(d, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(d, c.text),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}
