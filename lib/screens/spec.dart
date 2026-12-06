// A car's spec card: what the factory built against what is on the car
// now, with changes marked, and photos of the factory spec sheet.
import 'package:garage_money/garage_money.dart' show todayStr;
import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../models.dart';
import '../net_photo.dart';
import '../photos.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

/// The card on the overview. Tap to edit.
class SpecCard extends StatelessWidget {
  final Car car;
  const SpecCard({super.key, required this.car});

  @override
  Widget build(BuildContext context) {
    final lines = car.spec
        .where((l) => l.factory.isNotEmpty || l.now.isNotEmpty)
        .toList();
    final changed = lines.where((l) => l.changed).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(
          changed == 0 ? 'Spec' : 'Spec · $changed changed',
          trailing: TextButton(
            onPressed: () => openPage(context, SpecEditor(car: car)),
            child: Text(lines.isEmpty ? 'Add' : 'Edit'),
          ),
        ),
        if (lines.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: InkWell(
              onTap: () => openPage(context, SpecEditor(car: car)),
              child: const Text(
                'Write down what the factory built (body, colour, engine, '
                'gearbox, drive, options) and mark what has changed since.',
                style: TextStyle(color: PL.muted),
              ),
            ),
          )
        else
          InkWell(
            onTap: () => openPage(context, SpecEditor(car: car)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(children: [for (final l in lines) _row(l)]),
            ),
          ),
        if (car.specSheets.isNotEmpty)
          SizedBox(
            height: 72,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              children: [
                for (final s in car.specSheets)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: InkWell(
                      onTap: () => openPage(context, _SheetView(sheet: s)),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: NetPhoto(
                          imageUrl: s.thumb.isEmpty ? s.url : s.thumb,
                          width: 64,
                          height: 64,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _row(SpecLine l) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 84,
          child: Text(
            l.key,
            style: const TextStyle(color: PL.muted, fontSize: 13),
          ),
        ),
        Expanded(
          child: l.changed
              ? Text.rich(
                  TextSpan(
                    children: [
                      if (l.factory.isNotEmpty)
                        TextSpan(
                          text: '${l.factory}  ',
                          style: const TextStyle(
                            color: PL.muted,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                      TextSpan(
                        text: l.now,
                        style: const TextStyle(
                          color: PL.orange,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (l.tarih.isNotEmpty)
                        TextSpan(
                          text: '  ${fmtD(l.tarih)}',
                          style: const TextStyle(color: PL.muted, fontSize: 11),
                        ),
                    ],
                  ),
                )
              : Text(l.factory.isEmpty ? l.now : l.factory),
        ),
      ],
    ),
  );
}

class _SheetView extends StatelessWidget {
  final SpecSheet sheet;
  const _SheetView({required this.sheet});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(sheet.caption.isEmpty ? 'Spec sheet' : sheet.caption),
    ),
    body: InteractiveViewer(
      maxScale: 8,
      child: Center(
        child: NetPhoto(imageUrl: sheet.url, fit: BoxFit.contain),
      ),
    ),
  );
}

class _LineCtl {
  final TextEditingController key, factory, now, note;
  String tarih;
  _LineCtl(SpecLine l)
    : key = TextEditingController(text: l.key),
      factory = TextEditingController(text: l.factory),
      now = TextEditingController(text: l.now),
      note = TextEditingController(text: l.note),
      tarih = l.tarih;
  Map<String, dynamic> toMap() => {
    'key': key.text.trim(),
    'factory': factory.text.trim(),
    'now': now.text.trim(),
    'tarih': now.text.trim().isEmpty ? '' : tarih,
    'note': note.text.trim(),
  };
}

/// Edit the spec: one line per item, factory and now.
class SpecEditor extends StatefulWidget {
  final Car car;
  const SpecEditor({super.key, required this.car});
  @override
  State<SpecEditor> createState() => _SpecEditorState();
}

class _SpecEditorState extends State<SpecEditor> {
  late final lines = [
    for (final l
        in widget.car.spec.isNotEmpty
            ? widget.car.spec
            : [
                for (final k in specKeys)
                  SpecLine({
                    'key': k,
                    if (k == 'Colour') 'now': widget.car.color,
                  }),
              ])
      _LineCtl(l),
  ];
  late final sheets = [...widget.car.specSheets];
  bool uploading = false;

  void _save() {
    final st = StoreScope.of(context);
    st.saveCar({
      'spec': [
        for (final l in lines)
          if (l.key.text.trim().isNotEmpty) l.toMap(),
      ],
      'specSheets': [for (final s in sheets) s.toMap()],
    }, id: widget.car.id);
    Navigator.pop(context);
  }

  Future<void> _addSheet() async {
    final st = StoreScope.of(context);
    final bytes = await pickPhoto(context);
    if (bytes == null || !mounted) return;
    setState(() => uploading = true);
    try {
      final (url, thumb) = await uploadCarPhoto(st.uid, widget.car.id, bytes);
      if (mounted) {
        setState(() {
          sheets.add(SpecSheet({'url': url, 'thumb': thumb}));
          uploading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => uploading = false);
        snack(context, 'Upload failed: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Spec: factory and now')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Factory: what the car left the factory with. Now: fill in only '
          'what has changed; leave it empty when it is still original.',
          style: TextStyle(color: PL.muted, fontSize: 12),
        ),
        const SizedBox(height: 12),
        for (final (i, l) in lines.indexed)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 4, 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: l.key,
                          style: PL.heading(17),
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            hintText: 'What (e.g. Roof)',
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove line',
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => setState(() => lines.removeAt(i)),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: l.factory,
                          decoration: const InputDecoration(
                            labelText: 'Factory',
                            isDense: true,
                          ),
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6),
                        child: Icon(Icons.arrow_forward, size: 16),
                      ),
                      Expanded(
                        child: TextField(
                          controller: l.now,
                          onChanged: (v) {
                            if (l.tarih.isEmpty && v.trim().isNotEmpty) {
                              setState(() => l.tarih = todayStr());
                            }
                          },
                          decoration: const InputDecoration(
                            labelText: 'Now, if changed',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ),
                  if (l.now.text.trim().isNotEmpty)
                    Row(
                      children: [
                        TextButton.icon(
                          icon: const Icon(Icons.event, size: 16),
                          label: Text(
                            l.tarih.isEmpty
                                ? 'When changed?'
                                : 'Changed ${fmtD(l.tarih)}',
                          ),
                          onPressed: () async {
                            final d = await pickDate(context, l.tarih);
                            if (d != null) setState(() => l.tarih = d);
                          },
                        ),
                        Expanded(
                          child: TextField(
                            controller: l.note,
                            decoration: const InputDecoration(
                              hintText: 'Note (optional)',
                              isDense: true,
                              border: InputBorder.none,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        OutlinedButton.icon(
          icon: const Icon(Icons.add),
          label: const Text('Add a line'),
          onPressed: () =>
              setState(() => lines.add(_LineCtl(SpecLine(const {})))),
        ),
        const SectionTitle('Factory spec sheet'),
        const Text(
          'Photos of the option sticker, build sheet, window sticker or '
          'certificate.',
          style: TextStyle(color: PL.muted, fontSize: 12),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (i, s) in sheets.indexed)
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: NetPhoto(
                      imageUrl: s.thumb.isEmpty ? s.url : s.thumb,
                      width: 84,
                      height: 84,
                      fit: BoxFit.cover,
                    ),
                  ),
                  Positioned(
                    right: 0,
                    top: 0,
                    child: InkWell(
                      onTap: () => setState(() => sheets.removeAt(i)),
                      child: const CircleAvatar(
                        radius: 11,
                        backgroundColor: Colors.black54,
                        child: Icon(Icons.close, size: 14),
                      ),
                    ),
                  ),
                ],
              ),
            InkWell(
              onTap: uploading ? null : _addSheet,
              child: Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: PL.border),
                ),
                child: uploading
                    ? const Center(child: CircularProgressIndicator())
                    : const Icon(Icons.add_a_photo_outlined),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    ),
  );
}
