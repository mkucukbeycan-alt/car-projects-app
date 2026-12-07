// A car's spec card: what the factory built against what is on the car
// now, with changes marked, and photos of the factory spec sheet.
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../format.dart';
import '../models.dart';
import '../net_photo.dart';
import '../photos.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'part_record.dart';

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
                      onTap: () => openSheet(context, s),
                      child: SheetThumb(s, size: 64),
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

/// A spec sheet's thumbnail: the picture, or a PDF badge.
class SheetThumb extends StatelessWidget {
  final SpecSheet s;
  final double size;
  const SheetThumb(this.s, {super.key, this.size = 64});
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(6),
    child: s.isPdf
        ? Container(
            width: size,
            height: size,
            color: PL.surface2,
            child: const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.picture_as_pdf_outlined, color: PL.red),
                Text('PDF', style: TextStyle(fontSize: 11)),
              ],
            ),
          )
        : NetPhoto(
            imageUrl: s.thumb.isEmpty ? s.url : s.thumb,
            width: size,
            height: size,
            fit: BoxFit.cover,
          ),
  );
}

/// Opens a spec sheet: pictures in the app, PDFs in the PDF viewer.
Future<void> openSheet(BuildContext context, SpecSheet s) async {
  if (!s.isPdf) {
    openPage(context, _SheetView(sheet: s));
    return;
  }
  final ok = await launchUrl(
    Uri.parse(s.url),
    mode: LaunchMode.externalApplication,
  );
  if (!ok && context.mounted) snack(context, 'Could not open the PDF.');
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

  void dispose() {
    for (final c in [key, factory, now, note]) {
      c.dispose();
    }
  }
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
    final how = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.upload_file),
              title: const Text('PDF or picture file'),
              onTap: () => Navigator.pop(c, 'file'),
            ),
            ListTile(
              leading: const Icon(Icons.document_scanner_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(c, 'camera'),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (how == null || !mounted) return;
    Uint8List? bytes;
    var pdf = false;
    if (how == 'file') {
      final f = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
      );
      if (f == null) return;
      bytes = await f.xFile.readAsBytes();
      pdf = f.name.toLowerCase().endsWith('.pdf');
    } else {
      if (!mounted) return;
      bytes = await pickPhoto(context, camera: true);
    }
    if (bytes == null || !mounted) return;
    setState(() => uploading = true);
    try {
      final (url, thumb) = await uploadCarDoc(
        st.uid,
        widget.car.id,
        bytes,
        pdf: pdf,
      );
      if (mounted) {
        setState(() {
          sheets.add(
            SpecSheet({
              'url': url,
              'thumb': thumb,
              'mime': pdf ? 'application/pdf' : 'image/jpeg',
            }),
          );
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
  void dispose() {
    for (final x in lines) {
      x.dispose();
    }
    super.dispose();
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
                          // Show the date button; the date stays unknown
                          // until it is entered (no automatic today).
                          onChanged: (_) => setState(() {}),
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
                                ? 'When changed? Not known'
                                : 'Changed ${fmtD(l.tarih)}',
                          ),
                          onPressed: () async {
                            final d = await pickHistDate(
                              context,
                              l.tarih,
                              title: 'When was it changed?',
                            );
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
                  InkWell(
                    onTap: () => openSheet(context, s),
                    child: SheetThumb(s, size: 84),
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

/// Factory vs now: what the factory built beside what is on the car,
/// modified values in gold. The factory value is never overwritten, and
/// a missing factory value is shown as not recorded, never as original.
class FactoryVsNowPage extends StatelessWidget {
  final String carId;
  const FactoryVsNowPage({super.key, required this.carId});

  @override
  Widget build(BuildContext context) {
    final car = StoreScope.of(context).car(carId);
    if (car == null) {
      return const DeletedCarPage();
    }
    final lines = car.spec
        .where((l) => l.factory.isNotEmpty || l.now.isNotEmpty)
        .toList();
    final absent = StoreScope.of(context)
        .buildOf(car.id)
        .where((b) => b.isAbsent)
        .toList();
    const head = TextStyle(
      color: PL.muted,
      fontSize: 12,
      fontWeight: FontWeight.w600,
      letterSpacing: 1,
    );
    Widget cell(Widget w) =>
        Padding(padding: const EdgeInsets.fromLTRB(10, 10, 10, 10), child: w);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Factory vs now'),
        actions: [
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => openPage(context, SpecEditor(car: car)),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 40),
            children: [
              if (lines.isEmpty && absent.isEmpty)
                const Empty(
                  'Nothing written down yet. Tap the pencil and add what the '
                  'factory built; mark what is different now.',
                )
              else if (lines.isNotEmpty)
                Container(
                  decoration: BoxDecoration(
                    color: PL.surface,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Table(
                    columnWidths: const {
                      0: FlexColumnWidth(.8),
                      1: FlexColumnWidth(1),
                      2: FlexColumnWidth(1.2),
                    },
                    border: const TableBorder(
                      horizontalInside: BorderSide(color: PL.border),
                    ),
                    children: [
                      TableRow(
                        decoration: const BoxDecoration(color: PL.bg),
                        children: [
                          cell(const Text('ITEM', style: head)),
                          cell(const Text('FACTORY', style: head)),
                          cell(const Text('NOW', style: head)),
                        ],
                      ),
                      for (final l in lines)
                        TableRow(
                          children: [
                            cell(
                              Text(
                                l.key,
                                style: const TextStyle(color: PL.muted),
                              ),
                            ),
                            cell(
                              l.factory.isEmpty
                                  ? const Text(
                                      'Not recorded',
                                      style: TextStyle(
                                        color: PL.muted,
                                        fontStyle: FontStyle.italic,
                                      ),
                                    )
                                  : Text(l.factory),
                            ),
                            cell(_now(l)),
                          ],
                        ),
                    ],
                  ),
                ),
              if (absent.isNotEmpty) ...[
                const SectionTitle('Known absent'),
                const Padding(
                  padding: EdgeInsets.fromLTRB(4, 0, 4, 6),
                  child: Text(
                    'From the build sheet: parts and options the car does not '
                    'have. Edit them there.',
                    style: TextStyle(color: PL.muted, fontSize: 12),
                  ),
                ),
                for (final b in absent)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.block, color: PL.muted),
                      title: Text(b.name),
                      subtitle: Text(
                        [
                          'Not fitted',
                          b.confidence.isEmpty ? 'Unknown' : b.confidence,
                          b.note,
                        ].where((x) => x.isNotEmpty).join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => openPage(
                        context,
                        PartRecordPage(car: car, itemId: b.id),
                      ),
                    ),
                  ),
              ],
              if (car.specSheets.isNotEmpty) ...[
                const SectionTitle('Factory papers'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in car.specSheets)
                      InkWell(
                        onTap: () => openSheet(context, s),
                        child: SheetThumb(s, size: 88),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _now(SpecLine l) {
    final extra = [
      if (l.tarih.isNotEmpty) 'Changed ${fmtD(l.tarih)}',
      l.note,
    ].where((x) => x.isNotEmpty).join(' · ');
    final modified = l.changed && l.factory.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l.now.isEmpty ? l.factory : l.now,
          style: modified
              ? const TextStyle(color: PL.yellow, fontWeight: FontWeight.w700)
              : null,
        ),
        if (modified)
          const Text(
            'Modified',
            style: TextStyle(color: PL.yellow, fontSize: 11),
          ),
        if (extra.isNotEmpty)
          Text(extra, style: const TextStyle(color: PL.muted, fontSize: 11.5)),
      ],
    );
  }
}
