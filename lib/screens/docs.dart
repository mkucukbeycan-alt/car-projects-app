// A car's papers: registration (ruhsat), insurance, inspection, spec
// sheets, invoices and manuals, as PDFs or pictures, with the date each
// one runs out so nothing lapses unseen.
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart' show FieldValue;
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
import 'references.dart';
import 'spec.dart' show FactoryVsNowPage;

const docIcons = <String, IconData>{
  'Registration': Icons.badge_outlined,
  'Insurance': Icons.verified_user_outlined,
  'Inspection': Icons.fact_check_outlined,
  'Spec sheet': Icons.list_alt,
  'Invoice': Icons.receipt_long_outlined,
  'Manual': Icons.menu_book_outlined,
  "Owner's manual": Icons.menu_book_outlined,
  'Workshop manual': Icons.build_outlined,
  'Parts catalogue': Icons.view_list_outlined,
  'Wiring diagram': Icons.electrical_services_outlined,
  'Technical bulletin': Icons.campaign_outlined,
  referenceKind: Icons.collections_bookmark_outlined,
  'Other': Icons.description_outlined,
};

/// Papers that run out within [days] (or already have), soonest first.
List<CarDoc> dueSoon(List<CarDoc> docs, DateTime today, {int days = 30}) {
  // Only the newest paper of a kind counts: an old policy that ran out is
  // not due when this year's is on file.
  final newest = <String, CarDoc>{};
  for (final d in docs.where((d) => d.due.isNotEmpty)) {
    final k = '${d.kind}|${d.kind == 'Other' ? d.title : ''}';
    final o = newest[k];
    if (o == null || d.due.compareTo(o.due) > 0) newest[k] = d;
  }
  return newest.values.where((d) => d.daysLeft(today)! <= days).toList()
    ..sort((a, b) => a.due.compareTo(b.due));
}

/// "Insurance runs out in 12 days", "Inspection ran out 3 days ago".
String docDueText(CarDoc d, DateTime today) {
  final n = d.daysLeft(today);
  final name = d.title.isEmpty ? d.kind : d.title;
  if (n == null) return name;
  if (n < 0) return '$name ran out ${-n} day${n == -1 ? '' : 's'} ago';
  if (n == 0) return '$name runs out today';
  return '$name runs out in $n day${n == 1 ? '' : 's'}';
}

Future<void> openDoc(BuildContext context, CarDoc d) async {
  if (!d.isPdf) {
    openPage(
      context,
      Scaffold(
        appBar: AppBar(title: Text(d.title.isEmpty ? d.kind : d.title)),
        body: InteractiveViewer(
          maxScale: 8,
          child: Center(
            child: NetPhoto(imageUrl: d.url, fit: BoxFit.contain),
          ),
        ),
      ),
    );
    return;
  }
  final ok = await launchUrl(
    Uri.parse(d.url),
    mode: LaunchMode.externalApplication,
  );
  if (!ok && context.mounted) snack(context, 'Could not open the PDF.');
}

/// Vehicle papers (ownership, insurance, receipts) apart from technical
/// documents (spec sheets, manuals). Display only; kinds are unchanged.
const docGroups = [
  ('Vehicle papers', ['Registration', 'Insurance', 'Inspection', 'Invoice']),
  (
    'Technical',
    [
      'Spec sheet',
      'Manual',
      "Owner's manual",
      'Workshop manual',
      'Parts catalogue',
      'Wiring diagram',
      'Technical bulletin',
    ],
  ),
  // Renders, internet pictures and web pages (owner 2026-12-17): kept to
  // look things up, never facts about the car or its photos.
  ('References', [referenceKind]),
  ('Other', ['Other']),
];

class DocsPage extends StatelessWidget {
  final String carId;

  /// Shown inside the vehicle page: no app bar of its own.
  final bool embedded;
  const DocsPage({super.key, required this.carId, this.embedded = false});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = st.car(carId);
    if (car == null) return const DeletedCarPage();
    final all = st.docsOf(car.id);
    final today = DateTime.now();
    final soon = dueSoon(all, today);
    return Scaffold(
      backgroundColor: embedded ? Colors.transparent : null,
      appBar: embedded ? null : AppBar(title: Text('Documents · ${car.title}')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openPage(context, DocEditor(car: car)),
        icon: const Icon(Icons.add),
        label: const Text('Add document'),
      ),
      body: Searchable(
        hint: 'Find a document',
        chips: [
          for (final k in allDocKinds)
            if (all.any((d) => d.kind == k)) k,
        ],
        builder: (q, chip) {
          final refs = {for (final l in referencesOf(st, car.id)) l.id: l};
          final shown = all
              .where(
                (d) =>
                    (chip.isEmpty || d.kind == chip) &&
                    matchesQuery(q, [
                      d.kind,
                      d.title,
                      d.note,
                      d.tarih,
                      if (refs[d.id] case final l?)
                        ...referenceWords(st, car.id, l),
                    ]),
              )
              .toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
            children: [
              for (final d in soon)
                Card(
                  color: (d.daysLeft(today) ?? 0) < 0 ? PL.redDark : PL.surface,
                  child: ListTile(
                    leading: Icon(
                      Icons.notifications_active_outlined,
                      color: (d.daysLeft(today) ?? 0) < 0
                          ? Colors.white
                          : PL.yellow,
                    ),
                    title: Text(docDueText(d, today)),
                    subtitle: Text('Valid until ${fmtD(d.due)}'),
                    onTap: () => openPage(context, DocEditor(car: car, doc: d)),
                  ),
                ),
              if (all.isEmpty)
                const Empty(
                  'No documents yet. Add the registration, insurance, '
                  'inspection report, factory spec sheet or invoices, as a '
                  'PDF or a photo.',
                )
              else if (shown.isEmpty)
                const Empty('Nothing matches.'),
              for (final (group, kinds) in docGroups)
                if (group == 'References')
                // Always offered (unless filtered away), so the first
                // one can be added from here.
                ...[
                  if (shown.any((d) => d.kind == referenceKind) ||
                      (q.isEmpty && chip.isEmpty)) ...[
                    const SectionTitle(
                      'References',
                      trailing: Flexible(
                        child: Text(
                          'not facts about the car',
                          textAlign: TextAlign.right,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: PL.muted, fontSize: 12.5),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ReferencesList(
                        car: car,
                        items: [for (final d in shown) ?refs[d.id]],
                      ),
                    ),
                  ],
                ] else if (shown.any((d) => kinds.contains(d.kind)) ||
                    (group == 'Technical' &&
                        car.specSheets.isNotEmpty &&
                        chip.isEmpty)) ...[
                  SectionTitle(group),
                  if (group == 'Technical' &&
                      car.specSheets.isNotEmpty &&
                      chip.isEmpty)
                    ListTile(
                      leading: const Icon(Icons.alt_route),
                      title: const Text('Factory spec sheets'),
                      subtitle: Text(
                        '${car.specSheets.length} on Factory vs now',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () =>
                          openPage(context, FactoryVsNowPage(carId: car.id)),
                    ),
                  for (final k in kinds)
                    for (final d in shown.where((d) => d.kind == k))
                      _DocTile(car: car, d: d),
                ],
            ],
          );
        },
      ),
    );
  }
}

class _DocTile extends StatelessWidget {
  final Car car;
  final CarDoc d;
  const _DocTile({required this.car, required this.d});
  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final left = d.daysLeft(today);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: d.thumb.isNotEmpty
            ? NetPhoto(
                imageUrl: d.thumb,
                width: 48,
                height: 48,
                fit: BoxFit.cover,
              )
            : Container(
                width: 48,
                height: 48,
                color: PL.surface2,
                child: Icon(
                  d.isPdf ? Icons.picture_as_pdf_outlined : docIcons[d.kind],
                  color: d.isPdf ? PL.red : PL.muted,
                ),
              ),
      ),
      title: Text(d.title.isEmpty ? d.kind : d.title),
      subtitle: Text(
        [
          if (d.tarih.isNotEmpty) fmtD(d.tarih),
          if (d.due.isNotEmpty)
            left != null && left < 0
                ? 'ran out ${fmtD(d.due)}'
                : 'until ${fmtD(d.due)}',
        ].join(' · '),
      ),
      trailing: IconButton(
        tooltip: 'Edit',
        icon: const Icon(Icons.edit_outlined),
        onPressed: () => openPage(context, DocEditor(car: car, doc: d)),
      ),
      onTap: d.url.isEmpty ? null : () => openDoc(context, d),
    );
  }
}

class DocEditor extends StatefulWidget {
  final Car car;
  final CarDoc? doc;
  const DocEditor({super.key, required this.car, this.doc});
  @override
  State<DocEditor> createState() => _DocEditorState();
}

class _DocEditorState extends State<DocEditor> {
  late String kind = widget.doc?.kind ?? 'Registration';
  // Linked cars of a library document; a new document starts with this car.
  late final Set<String> cars = {
    ...?widget.doc?.cars,
    if (widget.doc == null || widget.doc!.fromLib) widget.car.id,
  };
  late final title = TextEditingController(text: widget.doc?.title ?? '');
  late final note = TextEditingController(text: widget.doc?.note ?? '');
  late String tarih = widget.doc?.tarih ?? ''; // historical: may be unknown
  late String due = widget.doc?.due ?? '';
  late String url = widget.doc?.url ?? '';
  late String thumb = widget.doc?.thumb ?? '';
  late String mime = widget.doc?.mime ?? '';
  bool busy = false;

  Future<void> _upload(Uint8List bytes, bool pdf) async {
    final st = StoreScope.of(context);
    setState(() => busy = true);
    try {
      final (u, t) = await uploadCarDoc(st.uid, widget.car.id, bytes, pdf: pdf);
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
    await _upload(bytes, f.name.toLowerCase().endsWith('.pdf'));
  }

  Future<void> _takePhoto() async {
    final bytes = await pickPhoto(context, camera: true);
    if (bytes != null) await _upload(bytes, false);
  }

  void _save() {
    final st = StoreScope.of(context);
    final d = widget.doc;
    final name = title.text.trim().isEmpty ? kind : title.text.trim();
    final data = {
      ...?d?.data,
      'kind': kind,
      'title': title.text.trim(),
      'url': url,
      'thumb': thumb,
      'mime': mime,
      'tarih': tarih,
      'due': due,
      'note': note.text.trim(),
    };
    if (d != null && !d.fromLib) {
      // An older document not yet copied: saved where it is.
      st.saveDoc(st.docsRef(widget.car.id), data, id: d.id);
    } else {
      // ADR-9: every new document goes to the garage library.
      st.saveDoc(st.libraryRef, {...data, 'cars': cars.toList()}, id: d?.id);
    }
    st.logChange(
      widget.car.id,
      d == null
          ? 'Documents: added $name'
          : (d.due != due && due.isNotEmpty
                ? 'Documents: $name now valid until $due'
                : 'Documents: updated $name'),
      group: 'Documents',
    );
    Navigator.pop(context);
  }

  @override
  void dispose() {
    title.dispose();
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final d = widget.doc;
    final dueLabel = switch (kind) {
      'Insurance' => 'Valid until',
      'Inspection' => 'Next inspection due',
      'Registration' => 'Valid until (if any)',
      _ => 'Runs out (optional)',
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(d == null ? 'New document' : 'Document'),
        actions: [
          if (d != null)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final others = d.cars.where((c) => c != widget.car.id);
                if (d.fromLib && others.isNotEmpty) {
                  // Linked to other cars too: only this car's link goes.
                  if (!await confirm(
                    context,
                    'Remove from ${widget.car.title}?',
                    'It stays in the library and with '
                        '${others.map((c) => st.car(c)?.title ?? c).join(', ')}.',
                    ok: 'Remove',
                  )) {
                    return;
                  }
                  st.libraryRef.doc(d.id).update({
                    'cars': FieldValue.arrayRemove([widget.car.id]),
                  });
                  st.logChange(
                    widget.car.id,
                    'Documents: ${d.title.isEmpty ? d.kind : d.title} '
                    'unlinked from this car',
                    group: 'Documents',
                  );
                  if (context.mounted) Navigator.pop(context);
                  return;
                }
                if (!context.mounted) return;
                if (await confirm(context, 'Delete this document?', '')) {
                  st.deleteDoc(
                    d.fromLib ? st.libraryRef : st.docsRef(widget.car.id),
                    d.id,
                  );
                  st.logChange(
                    widget.car.id,
                    'Documents: removed ${d.title.isEmpty ? d.kind : d.title}',
                    group: 'Documents',
                  );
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
            'Name (optional)',
            help: 'e.g. Kasko 2026–27, Ruhsat, TÜVTÜRK report',
          ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.event),
                  label: Text(
                    tarih.isEmpty
                        ? 'Issued: not known'
                        : 'Issued ${fmtD(tarih)}',
                  ),
                  onPressed: () async {
                    final p = await pickHistDate(
                      context,
                      tarih,
                      title: 'Date on the document',
                    );
                    if (p != null) setState(() => tarih = p);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.event_available),
                  label: Text(
                    due.isEmpty ? dueLabel : '$dueLabel: ${fmtD(due)}',
                  ),
                  onPressed: () async {
                    final p = await pickDate(context, due);
                    if (p != null) setState(() => due = p);
                  },
                ),
              ),
              if (due.isNotEmpty)
                IconButton(
                  tooltip: 'No date',
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => due = ''),
                ),
            ],
          ),
          tf(note, 'Notes', lines: 2, help: 'e.g. policy number, insurer'),
          const SizedBox(height: 8),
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
                onTap: () => openDoc(
                  context,
                  CarDoc('', {'url': url, 'mime': mime, 'title': title.text}),
                ),
              ),
            ),
          if (!busy && url.isEmpty)
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    icon: const Icon(Icons.upload_file),
                    label: const Text('PDF or picture'),
                    onPressed: _pickFile,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.document_scanner_outlined),
                    label: const Text('Take photo'),
                    onPressed: _takePhoto,
                  ),
                ),
              ],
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
