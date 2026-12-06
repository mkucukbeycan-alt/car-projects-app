// The build sheet of one car: what is actually on it against the factory
// original, how sure we are, and the photos that prove it. Photos live in
// one list per car; each can show several items, and untagged ones wait in
// the inbox.
import 'package:garage_money/garage_money.dart' show todayStr;
import 'package:material_ui/material_ui.dart';

import '../build.dart';
import '../format.dart';
import '../models.dart';
import '../net_photo.dart';
import '../photos.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'notebook.dart' show PasteRecordPage;

Color confidenceColor(String c) => switch (c) {
  'Confirmed' => PL.green,
  'Hypothesis' => PL.yellow,
  _ => PL.muted,
};

Color originColor(BuildItem b) => b.tags.contains('Upgrade')
    ? PL.purple
    : switch (b.maker) {
        'Original' => PL.blue,
        'Genuine' => PL.green,
        'Aftermarket' || 'Replaced, maker unknown' => PL.orange,
        _ => PL.muted,
      };

/// Picks a photo, uploads it and files it under [items] (inbox if empty).
Future<void> addPhoto(
  BuildContext context,
  Store st,
  Car car, {
  List<String> items = const [],
  String role = 'Overall',
}) async {
  final bytes = await pickPhoto(context);
  if (bytes == null || !context.mounted) return;
  snack(context, 'Uploading…');
  try {
    final (url, thumb) = await uploadCarPhoto(st.uid, car.id, bytes);
    st.saveDoc(st.photosRef(car.id), {
      'url': url,
      'thumb': thumb,
      'role': role,
      'tarih': todayStr(),
      'items': items,
    });
    if (context.mounted) snack(context, 'Photo saved');
  } catch (e) {
    if (context.mounted) snack(context, 'Upload failed: $e');
  }
}

class PhotoTile extends StatelessWidget {
  final CarPhoto p;
  final double size;
  final VoidCallback? onTap;
  const PhotoTile(this.p, {super.key, this.size = 84, this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: NetPhoto(
            imageUrl: p.thumb.isEmpty ? p.url : p.thumb,
            width: size,
            height: size,
            fit: BoxFit.cover,
          ),
        ),
        if (p.role != 'Overall')
          Positioned(
            left: 4,
            bottom: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              color: Colors.black54,
              child: Text(
                p.role == 'ID / number' ? 'ID' : p.role,
                style: const TextStyle(fontSize: 10, color: Colors.white),
              ),
            ),
          ),
      ],
    ),
  );
}

// ---------------- the tab ----------------

class BuildTab extends StatelessWidget {
  final Car car;
  const BuildTab({super.key, required this.car});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final items = st.buildOf(car.id);
    final inbox = st.photosOf(car.id).where((p) => p.inInbox).length;
    int n(bool Function(BuildItem) f) => items.where(f).length;
    final units = <String, List<BuildItem>>{};
    for (final b in items) {
      units.putIfAbsent(b.unit.isEmpty ? 'Other' : b.unit, () => []).add(b);
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Wrap(
            spacing: 22,
            runSpacing: 10,
            children: [
              Stat('${items.length}', 'Items'),
              Stat('${n((b) => b.changed)}', 'Not original', color: PL.orange),
              Stat(
                '${n((b) => b.confidence == 'Confirmed')}',
                'Confirmed',
                color: PL.green,
              ),
              Stat(
                '${n((b) => b.confidence == 'Hypothesis')}',
                'To confirm',
                color: PL.yellow,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.photo_library_outlined),
                label: Text('Photo inbox ($inbox)'),
                onPressed: () => openPage(context, PhotoInbox(car: car)),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.content_paste),
                label: const Text('Paste a table'),
                onPressed: () => openPage(context, PasteBuildPage(car: car)),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.description_outlined),
                label: const Text('Paste a whole record'),
                onPressed: () => openPage(context, PasteRecordPage(car: car)),
              ),
            ],
          ),
        ),
        for (final u in units.entries) ...[
          SectionTitle(u.key),
          for (final b in u.value) _BuildTile(car: car, item: b),
        ],
        if (items.isEmpty)
          const Empty(
            'No build sheet yet. Add parts with the + button, or paste a '
            'table (component, numbers, original or changed, confidence).',
          ),
      ],
    );
  }
}

class _BuildTile extends StatelessWidget {
  final Car car;
  final BuildItem item;
  const _BuildTile({required this.car, required this.item});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final ph = st.photosOfItem(car.id, item.id);
    final best =
        ph.where((p) => p.role == 'ID / number').firstOrNull ?? ph.firstOrNull;
    return ListTile(
      onTap: () => openPage(context, BuildItemPage(car: car, item: item)),
      leading: best == null
          ? Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: PL.surface2,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: PL.border),
              ),
              child: const Icon(Icons.settings_outlined, color: PL.muted),
            )
          : PhotoTile(best, size: 48),
      title: Text(item.name),
      subtitle: Text(
        [
          if (item.number.isNotEmpty) item.number,
          item.origin,
          if (item.place != 'Fitted') item.where,
          if (ph.isNotEmpty) '${ph.length} photo${ph.length == 1 ? '' : 's'}',
        ].join(' · '),
        style: TextStyle(fontSize: 12, color: originColor(item)),
      ),
      trailing: Pill(item.confidence, confidenceColor(item.confidence)),
    );
  }
}

// ---------------- one item ----------------

class BuildItemPage extends StatefulWidget {
  final Car car;
  final BuildItem? item;
  const BuildItemPage({super.key, required this.car, this.item});
  @override
  State<BuildItemPage> createState() => _BuildItemPageState();
}

class _BuildItemPageState extends State<BuildItemPage> {
  late final b = widget.item;
  late final unit = TextEditingController(text: b?.unit ?? '');
  late final name = TextEditingController(text: b?.name ?? '');
  late final number = TextEditingController(text: b?.number ?? '');
  late final note = TextEditingController(text: b?.note ?? '');
  late final refs = TextEditingController(text: b?.photoRefs ?? '');
  late String maker = b?.maker ?? 'Not known';
  late final Set<String> tags = {...?b?.tags};
  late String confidence = b?.confidence ?? 'Unknown';
  late String place = b?.place ?? 'Fitted';
  late String fate = b?.fate ?? '';
  String? id;

  @override
  void initState() {
    super.initState();
    id = b?.id;
  }

  Map<String, dynamic> get _data => {
    'unit': unit.text.trim(),
    'name': name.text.trim(),
    'number': number.text.trim(),
    'maker': maker,
    'tags': [
      for (final t in buildTags)
        if (tags.contains(t)) t,
    ],
    'origin': '',
    'confidence': confidence,
    'place': place,
    'fate': place == 'Fitted' ? '' : fate,
    'note': note.text.trim(),
    'photoRefs': refs.text.trim(),
    'src': b?.src ?? '',
    'ord': b?.ord ?? DateTime.now().millisecondsSinceEpoch,
  };

  /// Saves and returns the id (new items get one on first save).
  String _save(Store st) => id = st.saveBuild(widget.car.id, _data, id: id);

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = widget.car;
    final ph = id == null ? <CarPhoto>[] : st.photosOfItem(car.id, id!);
    final units = {
      for (final x in st.buildOf(car.id))
        if (x.unit.isNotEmpty) x.unit,
    }.toList();
    final hasId = ph.any((p) => p.role == 'ID / number');
    return Scaffold(
      appBar: AppBar(
        title: Text(b == null ? 'New build sheet item' : 'Build sheet item'),
        actions: [
          if (b != null)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirm(
                  context,
                  'Delete ${b!.name}?',
                  'Its photos stay; they go back to the inbox if they show '
                      'nothing else.',
                )) {
                  return;
                }
                for (final p in ph) {
                  st.saveDoc(st.photosRef(car.id), {
                    'url': p.url,
                    'thumb': p.thumb,
                    'role': p.role,
                    'tarih': p.tarih,
                    'caption': p.caption,
                    'items': [...p.items]..remove(b!.id),
                  }, id: p.id);
                }
                st.deleteBuild(car.id, b!);
                if (context.mounted) Navigator.pop(context);
              },
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          tf(name, 'Part', autofocus: b == null),
          tf(unit, 'Unit', help: 'e.g. Engine: 2.8 V6, Gearbox, Front axle'),
          if (units.isNotEmpty)
            ChoiceRow(units, unit.text, (u) => setState(() => unit.text = u)),
          tf(number, 'Casting / part numbers', lines: 2),
          const Text('Who made it'),
          const SizedBox(height: 6),
          ChoiceRow(buildMakers, maker, (v) => setState(() => maker = v)),
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text(
              "Original: the car's own factory part. Genuine: a maker's part, "
              'but not the one the car came with (e.g. a used Porsche motor).',
              style: TextStyle(color: PL.muted, fontSize: 12),
            ),
          ),
          const Text('What was done to it (pick any)'),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in buildTags)
                  FilterChip(
                    label: Text(t),
                    selected: tags.contains(t),
                    onSelected: (on) =>
                        setState(() => on ? tags.add(t) : tags.remove(t)),
                  ),
              ],
            ),
          ),
          const Text('How sure'),
          const SizedBox(height: 6),
          ChoiceRow(
            confidences,
            confidence,
            (v) => setState(() => confidence = v),
          ),
          if (confidence != 'Confirmed' && hasId && number.text.isNotEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'An ID photo is attached: if it shows this number, mark it '
                'Confirmed.',
                style: TextStyle(color: PL.yellow, fontSize: 12),
              ),
            ),
          const Text('Where it is'),
          const SizedBox(height: 6),
          ChoiceRow(buildWhere, place, (v) => setState(() => place = v)),
          if (place != 'Fitted') ...[
            const Text('What happens to it'),
            const SizedBox(height: 6),
            ChoiceRow(buildFates, fate, (v) => setState(() => fate = v)),
          ],
          tf(note, 'What it is / notes', lines: 4),
          tf(
            refs,
            'Photo files elsewhere',
            help: 'File names on your computer, e.g. V6/20250521_120630.jpg',
            lines: 2,
          ),
          SectionTitle('Photos (${ph.length})'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in ph)
                PhotoTile(
                  p,
                  onTap: () => openPage(context, PhotoPage(car: car, photo: p)),
                ),
              InkWell(
                onTap: () async {
                  if (name.text.trim().isEmpty) {
                    snack(context, 'Name the part first.');
                    return;
                  }
                  final role = await _askRole(context);
                  if (role == null || !context.mounted) return;
                  final i = _save(st);
                  setState(() {});
                  await addPhoto(context, st, car, items: [i], role: role);
                },
                child: Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: PL.border),
                  ),
                  child: const Icon(Icons.add_a_photo_outlined),
                ),
              ),
              InkWell(
                onTap: () async {
                  if (name.text.trim().isEmpty) {
                    snack(context, 'Name the part first.');
                    return;
                  }
                  final i = _save(st);
                  setState(() {});
                  await openPage(
                    context,
                    PhotoInbox(car: car, tagFor: i, tagName: name.text),
                  );
                },
                child: Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: PL.border),
                  ),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.photo_library_outlined),
                      Text('From inbox', style: TextStyle(fontSize: 11)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () {
              if (name.text.trim().isEmpty) {
                snack(context, 'Name the part.');
                return;
              }
              _save(st);
              Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

Future<String?> _askRole(BuildContext context) => showDialog<String>(
  context: context,
  builder: (d) => SimpleDialog(
    title: const Text('What does the photo show?'),
    children: [
      for (final r in photoRoles)
        SimpleDialogOption(
          onPressed: () => Navigator.pop(d, r),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(r),
          ),
        ),
    ],
  ),
);

// ---------------- photos ----------------

/// The car's untagged photos. With [tagFor], tapping one files it under
/// that item instead of opening it.
class PhotoInbox extends StatelessWidget {
  final Car car;
  final String? tagFor;
  final String tagName;
  const PhotoInbox({
    super.key,
    required this.car,
    this.tagFor,
    this.tagName = '',
  });

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final all = st.photosOf(car.id);
    final list = tagFor == null ? all.where((p) => p.inInbox).toList() : all;
    return Scaffold(
      appBar: AppBar(
        title: Text(tagFor == null ? 'Photo inbox' : 'Add photos: $tagName'),
      ),
      floatingActionButton: tagFor != null
          ? null
          : FloatingActionButton.extended(
              icon: const Icon(Icons.add_a_photo_outlined),
              label: const Text('Quick photo'),
              onPressed: () => addPhoto(context, st, car),
            ),
      body: list.isEmpty
          ? const Empty(
              'No photos waiting. Take quick photos here in the garage and '
              'tag them to parts later.',
            )
          : GridView.extent(
              padding: const EdgeInsets.all(12),
              maxCrossAxisExtent: 130,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              children: [
                for (final p in list)
                  Stack(
                    children: [
                      PhotoTile(
                        p,
                        size: 130,
                        onTap: () {
                          if (tagFor == null) {
                            openPage(context, PhotoPage(car: car, photo: p));
                          } else {
                            _toggle(st, car, p, tagFor!);
                          }
                        },
                      ),
                      if (tagFor != null && p.items.contains(tagFor))
                        const Positioned(
                          right: 4,
                          top: 4,
                          child: Icon(Icons.check_circle, color: PL.green),
                        ),
                    ],
                  ),
              ],
            ),
    );
  }
}

void _toggle(Store st, Car car, CarPhoto p, String item) {
  final items = [...p.items];
  items.contains(item) ? items.remove(item) : items.add(item);
  st.saveDoc(st.photosRef(car.id), {
    'url': p.url,
    'thumb': p.thumb,
    'role': p.role,
    'tarih': p.tarih,
    'caption': p.caption,
    'items': items,
  }, id: p.id);
}

class PhotoPage extends StatefulWidget {
  final Car car;
  final CarPhoto photo;
  const PhotoPage({super.key, required this.car, required this.photo});
  @override
  State<PhotoPage> createState() => _PhotoPageState();
}

class _PhotoPageState extends State<PhotoPage> {
  late String role = widget.photo.role;
  late final caption = TextEditingController(text: widget.photo.caption);
  late final items = {...widget.photo.items};

  void _save(Store st) {
    final p = widget.photo;
    st.saveDoc(st.photosRef(widget.car.id), {
      'url': p.url,
      'thumb': p.thumb,
      'role': role,
      'tarih': p.tarih,
      'caption': caption.text.trim(),
      'items': items.toList(),
    }, id: p.id);
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final p = widget.photo;
    final build = st.buildOf(widget.car.id);
    return Scaffold(
      appBar: AppBar(
        title: Text(fmtD(p.tarih)),
        actions: [
          IconButton(
            tooltip: 'Delete photo',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (await confirm(context, 'Delete this photo?', '')) {
                st.deleteDoc(st.photosRef(widget.car.id), p.id);
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          InteractiveViewer(
            maxScale: 6,
            child: NetPhoto(imageUrl: p.url, fit: BoxFit.contain),
          ),
          const SizedBox(height: 12),
          const Text('What it shows'),
          const SizedBox(height: 6),
          ChoiceRow(photoRoles, role, (v) => setState(() => role = v)),
          tf(caption, 'Caption'),
          SectionTitle('Parts in this photo (${items.length})'),
          for (final b in build)
            CheckboxListTile(
              value: items.contains(b.id),
              title: Text(b.name),
              subtitle: Text(b.unit),
              onChanged: (v) => setState(
                () => v == true ? items.add(b.id) : items.remove(b.id),
              ),
            ),
          if (build.isEmpty)
            const Empty('No build sheet items yet to tag this photo with.'),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {
              _save(st);
              Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

// ---------------- paste ----------------

class PasteBuildPage extends StatefulWidget {
  final Car car;
  const PasteBuildPage({super.key, required this.car});
  @override
  State<PasteBuildPage> createState() => _PasteBuildPageState();
}

class _PasteBuildPageState extends State<PasteBuildPage> {
  final text = TextEditingController();
  final unit = TextEditingController();
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final rows = parseBuildTable(text.text, unit: unit.text.trim());
    final units = {for (final r in rows) r['unit'] as String}.toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Paste a build sheet table')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Copy a table from a doc, a spreadsheet or a chat and paste it '
            'here. Columns it understands: component or part, numbers, '
            'original or changed, confidence, what it shows, photos. A '
            'heading above a table becomes the unit of its rows.',
            style: TextStyle(color: PL.muted),
          ),
          const SizedBox(height: 12),
          tf(unit, 'Unit for rows with no heading (optional)'),
          TextField(
            controller: text,
            minLines: 8,
            maxLines: 20,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Paste here',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            rows.isEmpty
                ? 'Nothing recognised yet.'
                : '${rows.length} items in ${units.length} '
                      'unit${units.length == 1 ? '' : 's'}: '
                      '${units.map((u) => u.isEmpty ? 'no unit' : u).join(', ')}',
          ),
          for (final r in rows.take(30))
            ListTile(
              dense: true,
              title: Text('${r['name']}'),
              subtitle: Text(
                [
                  r['number'],
                  r['origin'],
                  r['confidence'],
                ].where((x) => '$x'.isNotEmpty).join(' · '),
              ),
            ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: rows.isEmpty || busy
                ? null
                : () async {
                    setState(() => busy = true);
                    await st.addBuildItems(widget.car.id, rows);
                    if (context.mounted) {
                      snack(context, 'Added ${rows.length} items');
                      Navigator.pop(context);
                    }
                  },
            child: Text('Add ${rows.length} items'),
          ),
        ],
      ),
    );
  }
}
