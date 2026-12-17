// The garage library: owner's manuals, workshop manuals, parts catalogues
// and wiring diagrams, as stored PDFs or pictures or as web links. An item
// can be linked to cars and a system; linked items also show in that car's
// documents under Technical.
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../net_photo.dart';
import '../photos.dart';
import '../store.dart';
import '../systems.dart';
import '../theme.dart';
import '../widgets.dart';
import 'docs.dart' show openDoc;

/// Car documents not yet copied into the library (ADR-9): shown in the
/// Library from where they are until the copy in Data checks is run.
List<(Car, CarDoc)> carReferenceDocs(Store st) => [
  for (final c in st.cars)
    for (final d in st.docsOf(c.id))
      if (!d.fromLib) (c, d),
];

/// What the Library station counts: every document once.
int libraryCount(Store st) => st.documentCount;

IconData libraryIcon(LibraryItem l) => !l.hasFile
    ? Icons.link
    : l.isPdf
    ? Icons.picture_as_pdf_outlined
    : l.isPicture
    ? Icons.image_outlined
    : Icons.insert_drive_file_outlined;

/// Opens the file (PDF outside the app, picture full screen) or the link.
Future<void> openLibraryItem(BuildContext context, LibraryItem l) async {
  if (l.isPicture) {
    showPhotoFull(context, l.url, l.name);
    return;
  }
  final target = l.hasFile ? l.url : l.link;
  if (target.isEmpty) {
    snack(context, 'Nothing attached yet.');
    return;
  }
  final uri = Uri.tryParse(
    target.startsWith('http') ? target : 'https://$target',
  );
  final ok =
      uri != null && await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) snack(context, 'Could not open it.');
}

/// One line for an item: cars and system (and kind, outside its section).
String librarySub(
  Store st,
  LibraryItem l, {
  bool withCars = true,
  bool withKind = false,
}) => [
  if (withKind) l.kind,
  if (withCars)
    l.cars.isEmpty
        ? 'Whole garage'
        : l.cars.map((c) => st.car(c)?.title).nonNulls.join(', '),
  // Cars it belonged to that were deleted since (audit ARC-12).
  for (final f in l.formerCars)
    'was on ${f.isEmpty ? 'a deleted car' : f} (deleted)',
  l.system,
].where((x) => x.isNotEmpty).join(' · ');

class LibraryTile extends StatelessWidget {
  final LibraryItem item;
  final bool withCars;
  const LibraryTile(this.item, {super.key, this.withCars = true});
  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    return ListTile(
      leading: Icon(libraryIcon(item), color: PL.yellow),
      title: Text(item.name),
      subtitle: Text(
        [
          librarySub(st, item, withCars: withCars),
          item.note,
        ].where((x) => x.isNotEmpty).join('\n'),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => openLibraryItem(context, item),
      trailing: IconButton(
        tooltip: 'Edit',
        icon: const Icon(Icons.edit_outlined, size: 20),
        onPressed: () => openPage(context, LibraryEditor(item: item)),
      ),
    );
  }
}

class LibraryPage extends StatelessWidget {
  const LibraryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final all = st.library;
    final carDocs = carReferenceDocs(st);
    final cars = st.cars.where((c) => c.status != CarStatus.sold).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Library')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openPage(context, const LibraryEditor()),
        icon: const Icon(Icons.add),
        label: const Text('Add manual or catalogue'),
      ),
      body: Searchable(
        hint: 'Find a manual, catalogue or diagram',
        chips: [
          for (final c in cars)
            if (all.any((l) => l.cars.contains(c.id)) ||
                carDocs.any((x) => x.$1.id == c.id))
              c.title,
          if (all.any((l) => l.cars.isEmpty)) 'Whole garage',
        ],
        builder: (q, chip) {
          final shown = [
            for (final l in all)
              if ((chip.isEmpty ||
                      (chip == 'Whole garage'
                          ? l.cars.isEmpty
                          : l.cars.any((c) => st.car(c)?.title == chip))) &&
                  matchesQuery(q, [
                    l.title,
                    l.kind,
                    l.note,
                    l.system,
                    for (final c in l.cars) st.car(c)?.title ?? '',
                  ]))
                l,
          ];
          final docsShown = [
            for (final x in carDocs)
              if ((chip.isEmpty || chip == x.$1.title) &&
                  matchesQuery(q, [
                    x.$2.title,
                    x.$2.kind,
                    x.$2.note,
                    x.$1.title,
                  ]))
                x,
          ];
          return ListView(
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              if (all.isEmpty && carDocs.isEmpty)
                const Empty(
                  'No manuals yet. Add an owner\'s manual, workshop manual, '
                  'parts catalogue or wiring diagram as a PDF or picture, '
                  'or paste a web link to it. Link it to a car and it also '
                  'shows in that car\'s documents.',
                )
              else if (shown.isEmpty && docsShown.isEmpty)
                const Empty('Nothing matches.'),
              for (final k in allDocKinds)
                if (shown.any((l) => l.kind == k)) ...[
                  SectionTitle(k),
                  for (final l in shown.where((l) => l.kind == k))
                    LibraryTile(l),
                ],
              if (docsShown.isNotEmpty) ...[
                const SectionTitle('In car documents (not copied yet)'),
                for (final (c, d) in docsShown)
                  ListTile(
                    leading: Icon(
                      d.isPdf
                          ? Icons.picture_as_pdf_outlined
                          : Icons.image_outlined,
                    ),
                    title: Text(d.title.isEmpty ? d.kind : d.title),
                    subtitle: Text('${c.title} · ${d.kind}'),
                    onTap: d.url.isEmpty ? null : () => openDoc(context, d),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class LibraryEditor extends StatefulWidget {
  final LibraryItem? item;
  final String? carId; // pre-linked car when added from a car
  const LibraryEditor({super.key, this.item, this.carId});
  @override
  State<LibraryEditor> createState() => _LibraryEditorState();
}

class _LibraryEditorState extends State<LibraryEditor> {
  late String kind = widget.item?.kind ?? 'Workshop manual';
  late final title = TextEditingController(text: widget.item?.title ?? '');
  late final link = TextEditingController(text: widget.item?.link ?? '');
  late final note = TextEditingController(text: widget.item?.note ?? '');
  late final cars = {
    ...?widget.item?.cars,
    if (widget.carId != null) widget.carId!,
  };
  late String system = widget.item?.system ?? '';
  late String url = widget.item?.url ?? '';
  late String thumb = widget.item?.thumb ?? '';
  late String mime = widget.item?.mime ?? '';
  bool busy = false;

  @override
  void dispose() {
    title.dispose();
    link.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> _upload(Uint8List bytes, bool pdf) async {
    final st = StoreScope.of(context);
    setState(() => busy = true);
    try {
      final (u, t) = await uploadLibraryFile(st.uid, bytes, pdf: pdf);
      setState(() {
        url = u;
        thumb = t;
        mime = pdf ? 'application/pdf' : 'image/jpeg';
      });
    } catch (e) {
      if (mounted) snack(context, 'Upload failed: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _pickFile() async {
    final f = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
    );
    if (f == null) return;
    final bytes = await f.xFile.readAsBytes();
    if (bytes.length >= 25 * 1024 * 1024) {
      if (mounted) {
        snack(
          context,
          'Files up to 25 MB can be stored. For a bigger manual, paste a '
          'web link (e.g. OneDrive or Google Drive) instead.',
        );
      }
      return;
    }
    await _upload(bytes, f.name.toLowerCase().endsWith('.pdf'));
  }

  void _log(Store st, String what) {
    for (final c in cars) {
      st.logChange(c, 'Library: $what', group: 'Documents');
    }
  }

  void _save() {
    final st = StoreScope.of(context);
    final l = widget.item;
    if (url.isEmpty && link.text.trim().isEmpty && title.text.trim().isEmpty) {
      snack(context, 'Add a name, a file or a link.');
      return;
    }
    st.saveDoc(st.libraryRef, {
      ...?l?.data, // keeps dates, links and where it came from
      'kind': kind,
      'title': title.text.trim(),
      'url': url,
      'thumb': thumb,
      'mime': mime,
      'link': link.text.trim(),
      'cars': cars.toList(),
      'system': system,
      'note': note.text.trim(),
    }, id: l?.id);
    final name = title.text.trim().isEmpty ? kind : title.text.trim();
    _log(st, l == null ? 'added $name' : 'updated $name');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final l = widget.item;
    final garage = st.cars.where(
      (c) => c.status != CarStatus.sold || cars.contains(c.id),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(l == null ? 'Add to library' : 'Library item'),
        actions: [
          if (l != null)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (await confirm(context, 'Delete ${l.name}?', '')) {
                  st.deleteDoc(st.libraryRef, l.id);
                  _log(st, 'removed ${l.name}');
                  if (context.mounted) Navigator.pop(context);
                }
              },
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ChoiceRow(allDocKinds, kind, (v) => setState(() => kind = v)),
          tf(
            title,
            'Name',
            help: 'e.g. 997 Workshop Manual vol. 2, Ford 1974 parts catalogue',
          ),
          const Text('For which cars'),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final c in garage)
                FilterChip(
                  label: Text(c.title),
                  selected: cars.contains(c.id),
                  onSelected: (on) =>
                      setState(() => on ? cars.add(c.id) : cars.remove(c.id)),
                ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.only(top: 4, bottom: 12),
            child: Text(
              'None picked = the whole garage (e.g. a general manual).',
              style: TextStyle(color: PL.muted, fontSize: 12),
            ),
          ),
          const Text('System (optional)'),
          const SizedBox(height: 6),
          ChoiceRow(
            ['', ...systems],
            system,
            (v) => setState(() => system = v),
            labels: const {'': 'All'},
          ),
          tf(
            link,
            'Web link (optional)',
            kb: TextInputType.url,
            help:
                'For big manuals: a OneDrive or Google Drive share link, '
                'or the maker\'s web page',
          ),
          tf(note, 'Notes', lines: 2, help: 'e.g. covers MY2005–2008'),
          if (busy)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (url.isNotEmpty)
            Card(
              child: ListTile(
                leading: Icon(
                  mime == 'application/pdf'
                      ? Icons.picture_as_pdf_outlined
                      : Icons.image_outlined,
                  color: PL.red,
                ),
                title: Text(
                  mime == 'application/pdf'
                      ? 'PDF attached'
                      : 'Picture attached',
                ),
                subtitle: const Text('Tap to open'),
                trailing: TextButton(
                  onPressed: _pickFile,
                  child: const Text('Replace'),
                ),
                onTap: () => openLibraryItem(
                  context,
                  LibraryItem('', {
                    'url': url,
                    'mime': mime,
                    'title': title.text,
                  }),
                ),
              ),
            )
          else
            OutlinedButton.icon(
              icon: const Icon(Icons.upload_file),
              label: const Text('Attach a PDF or picture (up to 25 MB)'),
              onPressed: _pickFile,
            ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: busy ? null : _save,
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
