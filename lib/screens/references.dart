// References (owner 2026-12-17): pictures and web pages kept to look
// things up, such as a colour render of the 997 or a site that shows how
// to read a Mustang gearbox tag. They sit in the car's Documents as their
// own group and on the part they are tagged to. They are stored in the
// garage library with kind "Reference", never among the car's photos, so
// they can't mix into the restoration record, the before/after views or
// anything an AI reads as a fact about the car.
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart' show FieldValue;
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../net_photo.dart';
import '../photo_viewer.dart';
import '../photos.dart';
import '../store.dart';
import '../systems.dart';
import '../theme.dart';
import '../widgets.dart';
import 'inventory.dart' show pickBuildPosition;
import 'library.dart' show openLibraryItem;

/// The car's references, pictures first, then PDFs and links, each by
/// name.
List<LibraryItem> referencesOf(Store st, String carId, {String? partId}) {
  final out = [
    for (final l in st.library)
      if (l.isReference &&
          l.cars.contains(carId) &&
          (partId == null || l.parts.contains(partId)))
        l,
  ];
  out.sort((a, b) {
    final p = (isRefPicture(a) ? 0 : 1).compareTo(isRefPicture(b) ? 0 : 1);
    return p != 0 ? p : a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
  return out;
}

/// A stored picture (shown as a card); files and links are lines.
bool isRefPicture(LibraryItem l) => l.isPicture;

/// "PDF", "DWG file": what kind of file a reference holds.
String fileKind(LibraryItem l) {
  if (l.isPdf) return 'PDF';
  final n = l.fileName;
  return n.contains('.') ? '${n.split('.').last.toUpperCase()} file' : 'File';
}

/// The build sheet lines of [carId] a reference is tagged to.
List<BuildItem> referenceParts(Store st, String carId, LibraryItem l) => [
  for (final b in st.buildOf(carId))
    if (l.parts.contains(b.id)) b,
];

/// "parts-site.com" from a web address.
String linkHost(String link) {
  final t = link.trim();
  final u = Uri.tryParse(t.startsWith('http') ? t : 'https://$t');
  final h = u?.host ?? '';
  return h.startsWith('www.') ? h.substring(4) : h;
}

/// The words a reference is found by: its own, its system and parts.
List<String> referenceWords(Store st, String carId, LibraryItem l) => [
  l.title,
  l.note,
  l.link,
  l.system,
  referenceKind,
  for (final b in referenceParts(st, carId, l)) b.name,
];

class _Tags extends StatelessWidget {
  final String system;
  final List<String> parts;
  const _Tags(this.system, this.parts);
  @override
  Widget build(BuildContext context) {
    Widget tag(String t, Color bg, Color fg) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        t,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: fg, fontSize: 11.5),
      ),
    );
    if (system.isEmpty && parts.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final p in parts)
            tag(p, const Color(0xFF3D3524), const Color(0xFFE3CF86)),
          if (parts.isEmpty && system.isNotEmpty)
            tag(system, const Color(0xFF2C3A4D), const Color(0xFF9CC8FF)),
        ],
      ),
    );
  }
}

/// A reference picture as a small card: tap to see it, pencil to edit.
class ReferenceCard extends StatelessWidget {
  final Car car;
  final LibraryItem item;
  final bool tags;
  final VoidCallback? onTap; // default: the picture full screen
  const ReferenceCard({
    super.key,
    required this.car,
    required this.item,
    this.tags = true,
    this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final parts = referenceParts(st, car.id, item).map((b) => b.name).toList();
    return SizedBox(
      width: 168,
      child: Material(
        color: PL.surface2,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: PL.border),
        ),
        child: InkWell(
          key: ValueKey('ref-${item.id}'),
          onTap: onTap ?? () => openLibraryItem(context, item),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 100,
                child: NetPhoto(
                  imageUrl: item.thumb.isNotEmpty ? item.thumb : item.url,
                  fit: BoxFit.cover,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(9, 6, 2, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title.isEmpty ? 'Picture' : item.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13.5),
                          ),
                          if (tags) _Tags(item.system, parts),
                        ],
                      ),
                    ),
                    _EditButton(car: car, item: item),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditButton extends StatelessWidget {
  final Car car;
  final LibraryItem item;
  const _EditButton({required this.car, required this.item});
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 32,
    height: 32,
    child: IconButton(
      tooltip: 'Edit',
      padding: EdgeInsets.zero,
      iconSize: 18,
      icon: const Icon(Icons.edit_outlined, color: PL.muted),
      onPressed: () => openPage(context, ReferenceEditor(car: car, item: item)),
    ),
  );
}

/// A reference link or file as a line: tap to open (or download) it.
class ReferenceLinkTile extends StatelessWidget {
  final Car car;
  final LibraryItem item;
  final bool tags;
  const ReferenceLinkTile({
    super.key,
    required this.car,
    required this.item,
    this.tags = true,
  });
  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final parts = referenceParts(st, car.id, item).map((b) => b.name).toList();
    final file = item.hasFile;
    final pdf = item.isPdf;
    final host = file ? fileKind(item) : linkHost(item.link);
    return ListTile(
      key: ValueKey('ref-${item.id}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: PL.surface,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          pdf
              ? Icons.picture_as_pdf_outlined
              : file
              ? Icons.insert_drive_file_outlined
              : Icons.link,
          color: pdf ? PL.red : (file ? PL.yellow : PL.blue),
        ),
      ),
      title: Text(item.title.isEmpty ? host : item.title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (host.isNotEmpty) Text(host),
          if (tags) _Tags(item.system, parts),
        ],
      ),
      trailing: _EditButton(car: car, item: item),
      onTap: () => openLibraryItem(context, item),
    );
  }
}

/// References with the same name together (owner 2026-12-17): several
/// pictures uploaded at once share their words, so they land as one group.
/// Unnamed ones stay on their own. Order: as in [items].
List<List<LibraryItem>> referenceGroups(List<LibraryItem> items) {
  final by = <String, List<LibraryItem>>{};
  for (final l in items) {
    final t = l.title.trim().toLowerCase();
    by.putIfAbsent(t.isEmpty ? '#${l.id}' : t, () => []).add(l);
  }
  return [
    for (final g in by.values)
      [...g.where(isRefPicture), ...g.where((l) => !isRefPicture(l))],
  ];
}

String _count(List<LibraryItem> g) {
  final p = g.where(isRefPicture).length;
  final f = g.where((l) => l.hasFile && !l.isPicture).length;
  final k = g.length - p - f;
  String n(int c, String w) => '$c $w${c == 1 ? '' : 's'}';
  return [
    if (p > 0) n(p, 'picture'),
    if (f > 0) n(f, 'file'),
    if (k > 0) n(k, 'link'),
  ].join(' · ');
}

/// A group with pictures: the first as the cover, a stack edge and a count.
class _GroupCard extends StatelessWidget {
  final Car car;
  final List<LibraryItem> group;
  final bool tags;
  const _GroupCard({required this.car, required this.group, this.tags = true});
  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final first = group.first;
    final parts = {
      for (final l in group)
        for (final b in referenceParts(st, car.id, l)) b.name,
    }.toList();
    return SizedBox(
      width: 168,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // The stack edge: more than one inside.
          Positioned(
            left: 6,
            right: 6,
            top: -5,
            height: 20,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: PL.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: PL.border),
              ),
            ),
          ),
          Material(
            color: PL.surface2,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: PL.border),
            ),
            child: InkWell(
              key: ValueKey('ref-group-${first.title.trim().toLowerCase()}'),
              onTap: () => openPage(
                context,
                ReferenceGroupPage(car: car, title: first.title),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 100,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        NetPhoto(
                          imageUrl: first.thumb.isNotEmpty
                              ? first.thumb
                              : first.url,
                          fit: BoxFit.cover,
                        ),
                        Positioned(
                          right: 6,
                          bottom: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: .7),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.photo_library_outlined,
                                  size: 14,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${group.length}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(9, 6, 9, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          first.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13.5),
                        ),
                        Text(
                          _count(group),
                          style: const TextStyle(color: PL.muted, fontSize: 12),
                        ),
                        if (tags) _Tags(first.system, parts),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A group of files and links only: one line with a count.
class _GroupLine extends StatelessWidget {
  final Car car;
  final List<LibraryItem> group;
  final bool tags;
  const _GroupLine({required this.car, required this.group, this.tags = true});
  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final first = group.first;
    final parts = {
      for (final l in group)
        for (final b in referenceParts(st, car.id, l)) b.name,
    }.toList();
    return ListTile(
      key: ValueKey('ref-group-${first.title.trim().toLowerCase()}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: PL.surface,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(Icons.folder_outlined, color: PL.yellow),
      ),
      title: Text(first.title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Text(_count(group)), if (tags) _Tags(first.system, parts)],
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () =>
          openPage(context, ReferenceGroupPage(car: car, title: first.title)),
    );
  }
}

/// Everything of [car] named [title]: pictures (swipe through them full
/// screen), then files and links, and "Add more" with the same name.
class ReferenceGroupPage extends StatelessWidget {
  final Car car;
  final String title;
  const ReferenceGroupPage({super.key, required this.car, required this.title});
  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final key = title.trim().toLowerCase();
    final g = [
      for (final l in referencesOf(st, car.id))
        if (l.title.trim().toLowerCase() == key) l,
    ];
    final pics = g.where(isRefPicture).toList();
    final rest = g.where((l) => !isRefPicture(l)).toList();
    final first = g.firstOrNull;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 40),
        children: [
          if (g.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
              child: Text(
                '${_count(g)} · reference, not photos of ${car.title}',
                style: const TextStyle(color: PL.muted),
              ),
            ),
          if (pics.isNotEmpty)
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final (i, l) in pics.indexed)
                  ReferenceCard(
                    car: car,
                    item: l,
                    tags: false,
                    onTap: () => showPhotosFull(context, [
                      for (final p in pics) ViewerPhoto(p.url, p.name),
                    ], index: i),
                  ),
              ],
            ),
          for (final l in rest)
            ReferenceLinkTile(car: car, item: l, tags: false),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('ref-group-add'),
              icon: const Icon(Icons.add),
              label: const Text('Add more to this group'),
              onPressed: () => openPage(
                context,
                ReferenceEditor(
                  car: car,
                  title: title,
                  system: first?.system ?? '',
                  partId: first == null
                      ? null
                      : referenceParts(st, car.id, first).firstOrNull?.id,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pictures as cards, then links, then "Add". [partId]: the part page,
/// where new references start tagged to that part.
class ReferencesList extends StatelessWidget {
  final Car car;
  final List<LibraryItem> items;
  final String? partId;
  const ReferencesList({
    super.key,
    required this.car,
    required this.items,
    this.partId,
  });
  @override
  Widget build(BuildContext context) {
    final onPart = partId != null;
    final groups = referenceGroups(items);
    // A group with a picture is a card; one of files and links a line.
    final cards = [
      for (final g in groups)
        if (g.any(isRefPicture)) g,
    ];
    final lines = [
      for (final g in groups)
        if (!g.any(isRefPicture)) g,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (cards.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final g in cards)
                  if (g.length == 1)
                    ReferenceCard(car: car, item: g.single, tags: !onPart)
                  else
                    _GroupCard(car: car, group: g, tags: !onPart),
              ],
            ),
          ),
        for (final g in lines)
          if (g.length == 1)
            ReferenceLinkTile(car: car, item: g.single, tags: !onPart)
          else
            _GroupLine(car: car, group: g, tags: !onPart),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const ValueKey('ref-add'),
            icon: const Icon(Icons.add),
            label: Text(
              onPart
                  ? 'Add a reference for this part'
                  : 'Add a reference picture, file or link',
            ),
            onPressed: () =>
                openPage(context, ReferenceEditor(car: car, partId: partId)),
          ),
        ),
      ],
    );
  }
}

/// Adds or edits one reference: a picture, a file (PDF, DWG or any other
/// kind, owner 2026-12-17) or a link. A new one can take several pictures at once: each is saved as
/// its own reference with the same words, system and part.
class ReferenceEditor extends StatefulWidget {
  final Car car;
  final LibraryItem? item;
  final String? partId; // starts tagged to this part
  final String title, system; // a new one's words and system to start with
  const ReferenceEditor({
    super.key,
    required this.car,
    this.item,
    this.partId,
    this.title = '',
    this.system = '',
  });
  @override
  State<ReferenceEditor> createState() => _ReferenceEditorState();
}

enum RefType { picture, file, link }

class _ReferenceEditorState extends State<ReferenceEditor> {
  late RefType type = switch (widget.item) {
    null => RefType.picture,
    final l when l.isPicture => RefType.picture,
    final l when l.hasFile => RefType.file,
    _ => RefType.link,
  };
  bool get picture => type == RefType.picture;
  late final title = TextEditingController(
    text: widget.item?.title ?? widget.title,
  );
  late final link = TextEditingController(text: widget.item?.link ?? '');
  late String system = widget.item?.system ?? widget.system;
  late String part = '';
  List<Uint8List> picked = const [];
  Uint8List? fileBytes;
  String fileName = '';
  bool busy = false;

  @override
  void initState() {
    super.initState();
    part = widget.partId ?? '';
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final l = widget.item;
    if (l != null && part.isEmpty) {
      final st = StoreScope.of(context);
      part = referenceParts(st, widget.car.id, l).firstOrNull?.id ?? '';
    }
  }

  @override
  void dispose() {
    title.dispose();
    link.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final got = await pickPhotos();
    if (got.isEmpty || !mounted) return;
    setState(() => picked = widget.item == null ? got : [got.first]);
  }

  /// Any kind of file: PDF, DWG drawing, spreadsheet… (owner 2026-12-17).
  Future<void> _pickFile() async {
    final f = await FilePicker.pickFile();
    if (f == null) return;
    final bytes = await f.xFile.readAsBytes();
    if (!mounted) return;
    if (bytes.length >= 25 * 1024 * 1024) {
      snack(
        context,
        'Files up to 25 MB can be stored. For a bigger one, add a web link '
        '(e.g. OneDrive or Google Drive) instead.',
      );
      return;
    }
    setState(() {
      fileBytes = bytes;
      fileName = f.name;
      if (title.text.trim().isEmpty) {
        title.text = f.name.replaceAll(RegExp(r'\.[A-Za-z0-9]{1,5}$'), '');
      }
    });
  }

  Future<void> _save() async {
    final st = StoreScope.of(context);
    final l = widget.item;
    final car = widget.car;
    final web = link.text.trim();
    if (picture && picked.isEmpty && (l == null || !l.isPicture)) {
      snack(context, 'Choose a picture first.');
      return;
    }
    final file = type == RefType.file;
    if (file && fileBytes == null && (l == null || !l.hasFile || l.isPicture)) {
      snack(context, 'Choose the file first.');
      return;
    }
    if (type == RefType.link && web.isEmpty) {
      snack(context, 'Paste the web address first.');
      return;
    }
    // Part links of other cars (or physical parts) are kept as they are.
    final mine = {for (final b in st.buildOf(car.id)) b.id};
    final parts = [
      for (final p in l?.parts ?? const <String>[])
        if (!mine.contains(p)) p,
      if (part.isNotEmpty) part,
    ];
    final base = {
      ...?l?.data, // keeps dates, links and other cars
      'kind': referenceKind,
      'title': title.text.trim(),
      'link': type == RefType.link ? web : '',
      'cars': l == null ? [car.id] : l.cars,
      'system': system,
      'parts': parts,
    };
    if (type == RefType.link) {
      base
        ..['url'] = ''
        ..['thumb'] = ''
        ..['mime'] = '';
    }
    setState(() => busy = true);
    try {
      if (file && fileBytes != null) {
        // PDFs and pictures go where they always went; any other kind
        // (DWG…) is kept as it is under library/files/.
        final mime = mimeFor(fileName);
        final String u, t;
        if (mime == 'application/pdf' || mime.startsWith('image/')) {
          (u, t) = await uploadLibraryFile(
            st.uid,
            fileBytes!,
            pdf: mime == 'application/pdf',
          );
        } else {
          u = await uploadLibraryAnyFile(st.uid, fileBytes!, fileName, mime);
          t = '';
        }
        st.saveDoc(st.libraryRef, {
          ...base,
          'url': u,
          'thumb': t,
          'mime': mime.startsWith('image/') ? 'image/jpeg' : mime,
          'fileName': fileName,
        }, id: l?.id);
      } else if (picture && picked.isNotEmpty) {
        for (final (i, bytes) in picked.indexed) {
          final (u, t) = await uploadLibraryFile(st.uid, bytes, pdf: false);
          st.saveDoc(st.libraryRef, {
            ...base,
            'url': u,
            'thumb': t,
            'mime': 'image/jpeg',
          }, id: i == 0 ? l?.id : null);
        }
      } else {
        st.saveDoc(st.libraryRef, base, id: l?.id);
      }
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        snack(context, 'Upload failed: $e');
      }
      return;
    }
    final name = title.text.trim().isNotEmpty
        ? title.text.trim()
        : picture
        ? (picked.length > 1 ? '${picked.length} pictures' : 'a picture')
        : file
        ? fileName
        : linkHost(web);
    st.logChange(
      car.id,
      'References: ${l == null ? 'added' : 'updated'} $name',
      group: 'Documents',
    );
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final st = StoreScope.of(context);
    final l = widget.item!;
    final car = widget.car;
    final others = l.cars.where((c) => c != car.id);
    if (others.isNotEmpty) {
      st.libraryRef.doc(l.id).update({
        'cars': FieldValue.arrayRemove([car.id]),
      });
    } else {
      if (!await confirm(context, 'Delete ${l.name}?', '')) return;
      st.deleteDoc(st.libraryRef, l.id);
    }
    st.logChange(car.id, 'References: removed ${l.name}', group: 'Documents');
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final l = widget.item;
    final car = widget.car;
    final partLine = st.buildOf(car.id).where((b) => b.id == part).firstOrNull;
    final had = l != null && isRefPicture(l);
    final hadFile = l != null && l.hasFile && !l.isPicture;
    return Scaffold(
      appBar: AppBar(
        title: Text(l == null ? 'Add a reference' : 'Reference'),
        actions: [
          if (l != null)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (l == null)
            SegmentedButton<RefType>(
              segments: const [
                ButtonSegment(
                  value: RefType.picture,
                  icon: Icon(Icons.image_outlined),
                  label: Text('Picture'),
                ),
                ButtonSegment(
                  value: RefType.file,
                  icon: Icon(Icons.attach_file),
                  label: Text('File'),
                ),
                ButtonSegment(
                  value: RefType.link,
                  icon: Icon(Icons.link),
                  label: Text('Link'),
                ),
              ],
              selected: {type},
              onSelectionChanged: (v) => setState(() => type = v.first),
            ),
          const SizedBox(height: 6),
          Text(switch (type) {
            RefType.picture =>
              'A render, screenshot or internet picture. It is kept '
                  'apart from ${car.title}\'s own photos.',
            RefType.file =>
              'A PDF, DWG drawing or any other file, up to 25 MB. Files '
                  'the app can\'t show open in another app or download.',
            RefType.link => 'A web page you look things up on.',
          }, style: const TextStyle(color: PL.muted, fontSize: 12.5)),
          const SizedBox(height: 14),
          if (picture) ...[
            if (picked.isNotEmpty)
              SizedBox(
                height: 84,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final b in picked)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.memory(
                            b,
                            width: 84,
                            height: 84,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                  ],
                ),
              )
            else if (had)
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  height: 160,
                  child: NetPhoto(
                    imageUrl: l.thumb.isNotEmpty ? l.thumb : l.url,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey('ref-pick'),
              icon: const Icon(Icons.photo_library_outlined),
              label: Text(
                picked.isNotEmpty || had
                    ? 'Choose another picture'
                    : l == null
                    ? 'Choose pictures (one or many)'
                    : 'Choose a picture',
              ),
              onPressed: busy ? null : _pick,
            ),
            const SizedBox(height: 16),
          ] else if (type == RefType.file) ...[
            if (fileBytes != null || hadFile)
              Card(
                child: ListTile(
                  leading: const Icon(
                    Icons.insert_drive_file_outlined,
                    color: PL.yellow,
                  ),
                  title: Text(
                    fileBytes != null ? fileName : '${fileKind(l!)} attached',
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    fileBytes != null
                        ? '${(fileBytes!.length / 1024 / 1024).toStringAsFixed(1)} MB'
                        : 'Tap to open',
                  ),
                  onTap: fileBytes == null && l != null
                      ? () => openLibraryItem(context, l)
                      : null,
                ),
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey('ref-pick-file'),
              icon: const Icon(Icons.upload_file),
              label: Text(
                fileBytes != null || hadFile
                    ? 'Choose another file'
                    : 'Choose a file (PDF, DWG…)',
              ),
              onPressed: busy ? null : _pickFile,
            ),
            const SizedBox(height: 16),
          ] else
            tf(link, 'Web address', kb: TextInputType.url),
          tf(
            title,
            'What is it',
            help: switch (type) {
              RefType.picture => 'e.g. GT Silver with black wheels',
              RefType.file => 'e.g. 997 colour and trim brochure',
              RefType.link => 'e.g. How to read the Toploader tag',
            },
          ),
          const Text('System (optional)'),
          const SizedBox(height: 6),
          ChoiceRow(
            ['', ...systems],
            system,
            (v) => setState(() => system = v),
            labels: const {'': 'None'},
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('ref-part'),
                  icon: const Icon(Icons.settings_outlined),
                  label: Text(
                    partLine == null
                        ? 'Which part? (optional)'
                        : 'Part: ${partLine.name}',
                    overflow: TextOverflow.ellipsis,
                  ),
                  onPressed: () async {
                    final b = await pickBuildPosition(
                      context,
                      st,
                      car,
                      title: 'Which part is it about?',
                    );
                    if (b == null) return;
                    setState(() {
                      part = b.id;
                      if (system.isEmpty) system = b.system;
                    });
                  },
                ),
              ),
              if (partLine != null)
                IconButton(
                  tooltip: 'No part',
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => part = ''),
                ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'With a part, it also shows on that part\'s page.',
              style: TextStyle(color: PL.muted, fontSize: 12),
            ),
          ),
          const SizedBox(height: 20),
          if (busy)
            const Center(child: CircularProgressIndicator())
          else
            FilledButton(
              key: const ValueKey('ref-save'),
              onPressed: _save,
              child: Text(
                picked.length > 1 ? 'Save ${picked.length} pictures' : 'Save',
              ),
            ),
        ],
      ),
    );
  }
}
