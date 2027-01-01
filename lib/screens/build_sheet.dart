// The build sheet of one car: what is actually on it against the factory
// original, how sure we are, and the photos that prove it. Photos live in
// one list per car; each can show several items, and untagged ones wait in
// the inbox.
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart' show FieldValue;
import 'package:garage_money/garage_money.dart' show todayStr;
import 'package:material_ui/material_ui.dart';

import '../build.dart';
import '../photo_meta.dart';
import '../format.dart';
import '../inventory.dart'
    show groupCounts, groupItems, groupName, itemGroupKey;
import '../models.dart';
import '../net_photo.dart';
import '../photos.dart';
import '../store.dart';
import '../sub_levels.dart';
import '../systems.dart';
import '../tidy_parts.dart';
import 'parts_map.dart';
import 'tidy_parts_page.dart';
import '../theme.dart';
import '../widgets.dart';
import 'sub_levels_page.dart' show pickFolder;
import 'notebook.dart' show PasteRecordPage;
import 'inventory.dart'
    show ItemTile, askWhen, looseOnCar, pickStockFor, pickStockGroupFor;
import 'part_record.dart';
import 'car_photos.dart';
import 'job_photos.dart' show pickJobFor;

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

/// Everything stored for a photo, to save it again with a few changes.
Map<String, dynamic> photoData(CarPhoto p) => {
  'url': p.url,
  'thumb': p.thumb,
  'role': p.role,
  'tarih': p.tarih,
  'caption': p.caption,
  'system': p.system,
  'also': p.also,
  'items': p.items,
  'partNo': p.partNo,
  'note': p.note,
  'parts': p.parts,
  'roles': p.roles,
  'taken': p.taken,
  if (p.leaveOut) 'leaveOut': true,
};

/// Picks a photo, uploads it and files it under [items] (inbox if nothing
/// says what it is). Returns the new photos' ids.
Future<List<String>> addPhoto(
  BuildContext context,
  Store st,
  Car car, {
  List<String> items = const [],
  List<String> parts = const [], // physical items (spares) it shows
  String role = 'Condition',
  String system = '',
  String caption = '',
  String partNo = '',
  String note = '',
  bool camera = false,
  bool many = false, // gallery: pick several, all filed the same way
}) async {
  final List<Uint8List> picked;
  if (many && !camera) {
    picked = await pickPhotos();
  } else {
    final one = await pickPhoto(context, camera: camera);
    picked = [?one];
  }
  if (picked.isEmpty || !context.mounted) return const [];
  final ids = <String>[];
  var done = 0;
  for (final bytes in picked) {
    if (!context.mounted) return ids;
    snack(
      context,
      picked.length == 1
          ? 'Uploading…'
          : 'Uploading ${done + 1} of ${picked.length}…',
    );
    try {
      // Read before upload (a PNG or edited copy may lose its EXIF).
      final taken = captureDate(bytes);
      final (url, thumb) = await uploadCarPhoto(st.uid, car.id, bytes);
      ids.add(
        st.saveDoc(st.photosRef(car.id), {
          'url': url,
          'thumb': thumb,
          'role': role,
          'tarih': todayStr(), // uploaded
          if (taken.isNotEmpty) 'taken': taken,
          'system': system,
          'caption': caption,
          'items': items,
          if (parts.isNotEmpty) 'parts': parts,
          if (partNo.isNotEmpty) 'partNo': partNo,
          if (note.isNotEmpty) 'note': note,
        }),
      );
      done++;
    } catch (e) {
      if (context.mounted) snack(context, 'Upload failed: $e');
    }
  }
  if (context.mounted && done > 0) {
    snack(context, done == 1 ? 'Photo saved' : '$done photos saved');
  }
  return ids;
}

const _short = {
  'Part identification': 'Part ID',
  'Installation proof': 'Fitted',
};

bool _isId(CarPhoto p) =>
    p.role == 'Part number' || p.role == 'Part identification';

class PhotoTile extends StatelessWidget {
  final CarPhoto p;
  final double size;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// null: not choosing; true/false: ticked or not (v0.30.0).
  final bool? selected;

  /// Shows a small green tick: the photo is sorted (v0.31.0).
  final bool sorted;
  const PhotoTile(
    this.p, {
    super.key,
    this.size = 84,
    this.onTap,
    this.onLongPress,
    this.selected,
    this.sorted = false,
  });
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    onLongPress: onLongPress,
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
        if (p.role != 'Condition')
          Positioned(
            left: 4,
            bottom: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              color: Colors.black54,
              child: Text(
                _short[p.role] ?? p.role,
                style: const TextStyle(fontSize: 10, color: Colors.white),
              ),
            ),
          ),
        if (p.leaveOut)
          const Positioned(
            right: 4,
            top: 4,
            child: Tooltip(
              message: 'Left out of presentation',
              child: CircleAvatar(
                radius: 10,
                backgroundColor: Colors.black54,
                child: Icon(
                  Icons.visibility_off_outlined,
                  size: 13,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        if (sorted && selected == null)
          const Positioned(
            right: 4,
            bottom: 4,
            child: Icon(
              Icons.check_circle,
              size: 18,
              color: PL.green,
              shadows: [Shadow(blurRadius: 3)],
            ),
          ),
        if (selected == true)
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black38,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: PL.red, width: 3),
              ),
            ),
          ),
        if (selected != null)
          Positioned(
            left: 4,
            top: 4,
            child: Icon(
              selected! ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 22,
              color: selected! ? PL.red : Colors.white,
              shadows: const [Shadow(blurRadius: 3)],
            ),
          ),
      ],
    ),
  );
}

// ---------------- the tab ----------------

class BuildTab extends StatefulWidget {
  final Car car;
  final bool offOnly; // start on the parts taken off the car
  const BuildTab({super.key, required this.car, this.offOnly = false});
  @override
  State<BuildTab> createState() => _BuildTabState();
}

/// What the stat boxes filter by.
enum _View { all, changed, confirmed, off, absent }

class _BuildTabState extends State<BuildTab> {
  String q = '';
  String? sys; // wide screens: the system on the right; null = first
  late _View view = widget.offOnly ? _View.off : _View.all;

  bool _inView(BuildItem b) => switch (view) {
    _View.all => true,
    _View.changed => b.isPart && b.changed,
    _View.confirmed => b.isPart && b.confidence == 'Confirmed',
    _View.off => b.isOff,
    _View.absent => b.isAbsent,
  };

  void _imports(BuildContext context, Car car, int inbox) =>
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.content_paste),
                title: const Text('Paste a table'),
                subtitle: const Text('Component, numbers, maker, confidence'),
                onTap: () {
                  Navigator.pop(c);
                  openPage(context, PasteBuildPage(car: car));
                },
              ),
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: const Text('Paste a whole record'),
                subtitle: const Text('From a ChatGPT, Gemini or Claude chat'),
                onTap: () {
                  Navigator.pop(c);
                  openPage(context, PasteRecordPage(car: car));
                },
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final car = widget.car;
    final st = StoreScope.of(context);
    final items = st.buildOf(car.id);
    final inbox = st.photosOf(car.id).where((p) => p.inInbox).length;
    int n(bool Function(BuildItem) f) => items.where(f).length;
    final words = q.toLowerCase().split(RegExp(r'\s+'))..remove('');
    final filtering = q.isNotEmpty || view != _View.all;
    final ids = {for (final b in items) b.id};
    final shown = items.where((b) {
      // Facts are listed on their own, below the parts (owner 2026-12-15).
      if (b.isFact) return false;
      // A part on a unit shows under it, unless a filter is on.
      if (!filtering && b.on.isNotEmpty && ids.contains(b.on)) return false;
      if (!_inView(b)) return false;
      final hay =
          '${b.name} ${b.unit} ${b.number} ${b.note} ${b.origin} '
                  '${b.where} ${b.system} ${b.also.join(' ')} '
                  '${b.subcomponent}'
              .toLowerCase();
      return words.every(hay.contains);
    }).toList();
    final bySys = <String, List<BuildItem>>{};
    for (final b in shown) {
      for (final x in {b.system, ...b.also}) {
        bySys.putIfAbsent(x, () => []).add(b);
      }
    }
    final facts = carFacts(items);
    final tidy = tidyProposals(items).length + doubleCounts(items).length;
    Widget stat(int v, String label, Color colour, _View me) => Expanded(
      child: Material(
        color: view == me && me != _View.all ? PL.surface2 : PL.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
            color: view == me && me != _View.all ? colour : Colors.transparent,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() => view = view == me ? _View.all : me),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  child: Text('$v', style: PL.display(30, color: colour)),
                ),
                Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: PL.muted,
                    fontSize: 13,
                    height: 1.15,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final head = [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        child: Row(
          children: [
            stat(n((b) => b.isPart), 'Parts', PL.text, _View.all),
            const SizedBox(width: 8),
            stat(
              n((b) => b.isPart && b.changed),
              'Not original',
              PL.orange,
              _View.changed,
            ),
            const SizedBox(width: 8),
            stat(
              n((b) => b.isPart && b.confidence == 'Confirmed'),
              'Confirmed',
              PL.green,
              _View.confirmed,
            ),
            const SizedBox(width: 8),
            stat(n((b) => b.isOff), 'Off the car', PL.yellow, _View.off),
            if (n((b) => b.isAbsent) > 0) ...[
              const SizedBox(width: 8),
              stat(n((b) => b.isAbsent), 'Not fitted', PL.muted, _View.absent),
            ],
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.account_tree_outlined, size: 18),
                label: const Text('Parts map'),
                onPressed: () => openPage(context, PartsMapPage(car: car)),
              ),
            ),
            if (tidy > 0) ...[
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: PL.orange),
                  icon: const Icon(Icons.rule, size: 18),
                  label: Text('Check $tidy'),
                  onPressed: () => openPage(context, TidyPartsPage(car: car)),
                ),
              ),
            ],
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
        child: TextField(
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: 'Find a part, number or note',
            isDense: true,
            suffixIcon: view == _View.all
                ? null
                : InputChip(
                    label: Text(switch (view) {
                      _View.changed => 'Not original',
                      _View.confirmed => 'Confirmed',
                      _View.off => 'Off the car',
                      _View.absent => 'Not fitted',
                      _View.all => '',
                    }),
                    onDeleted: () => setState(() => view = _View.all),
                  ),
          ),
          onChanged: (v) => setState(() => q = v),
        ),
      ),
    ];
    final factsCard = facts.isEmpty || filtering
        ? null
        : Card(
            margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              key: const PageStorageKey('sys-facts'),
              shape: const Border(),
              leading: const Icon(Icons.info_outline),
              title: const Text('Car facts'),
              subtitle: const Text('Numbers and colours, not parts'),
              trailing: Text(
                '${facts.length}',
                style: const TextStyle(color: PL.muted),
              ),
              children: [for (final b in facts) _BuildTile(car: car, item: b)],
            ),
          );
    final foot = Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
      child: Wrap(
        spacing: 4,
        children: [
          TextButton.icon(
            icon: const Icon(Icons.upload_outlined, size: 18),
            label: const Text('Import records'),
            style: TextButton.styleFrom(foregroundColor: PL.muted),
            onPressed: () => _imports(context, car, inbox),
          ),
          if (inbox > 0)
            TextButton.icon(
              icon: const Icon(Icons.photo_library_outlined, size: 18),
              label: Text('Untagged photos ($inbox)'),
              onPressed: () => openPage(context, PhotoInbox(car: car)),
            ),
        ],
      ),
    );
    final empty = items.isEmpty
        ? const Empty(
            'No parts yet. Add parts with the + button, or import a table '
            'or a whole record.',
          )
        : shown.isEmpty
        ? const Empty('Nothing matches.')
        : null;

    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth >= 760) {
          final present = [
            for (final x in systems)
              if (bySys[x] != null) x,
          ];
          final cur = sys != null && present.contains(sys)
              ? sys!
              : present.firstOrNull;
          final list = cur == null ? const <BuildItem>[] : bySys[cur]!;
          return ListView(
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              ...head,
              ?empty,
              if (cur != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: box.maxWidth * .34,
                        child: Column(
                          children: [
                            for (final x in present)
                              _SystemRow(
                                system: x,
                                count: bySys[x]!.length,
                                selected: x == cur,
                                onTap: () => setState(() => sys = x),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(2, 4, 2, 8),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      cur,
                                      style: const TextStyle(
                                        fontSize: 24,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${list.length} record'
                                    '${list.length == 1 ? '' : 's'}',
                                    style: const TextStyle(color: PL.muted),
                                  ),
                                ],
                              ),
                            ),
                            for (final b in list)
                              Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                child: Column(
                                  children: [
                                    _BuildTile(car: car, item: b),
                                    if (!filtering)
                                      for (final x in allLinesOn(
                                        b.id,
                                        items,
                                      ).where((x) => !x.isFact))
                                        _BuildTile(
                                          car: car,
                                          item: x,
                                          indent: true,
                                        ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ?factsCard,
              const Divider(height: 28),
              foot,
            ],
          );
        }
        return ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            ...head,
            ?empty,
            for (final x in systems)
              if (bySys[x] case final list?)
                Card(
                  margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                  clipBehavior: Clip.antiAlias,
                  child: ExpansionTile(
                    key: PageStorageKey('sys-$x-$filtering'),
                    initiallyExpanded: filtering,
                    shape: const Border(),
                    leading: Icon(systemIcons[x]),
                    title: Text(x),
                    trailing: Text(
                      '${list.length}',
                      style: const TextStyle(color: PL.muted),
                    ),
                    children: [
                      for (final b in list) ...[
                        _BuildTile(car: car, item: b),
                        if (!filtering)
                          for (final x in allLinesOn(
                            b.id,
                            items,
                          ).where((x) => !x.isFact))
                            _BuildTile(car: car, item: x, indent: true),
                      ],
                    ],
                  ),
                ),
            ?factsCard,
            foot,
          ],
        );
      },
    );
  }
}

/// A system in the left column of the wide build sheet.
class _SystemRow extends StatelessWidget {
  final String system;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  const _SystemRow({
    required this.system,
    required this.count,
    required this.selected,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: selected ? PL.surface : PL.surface2,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Icon(
                systemIcons[system],
                size: 20,
                color: selected ? PL.red : PL.muted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  system,
                  style: TextStyle(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ),
              Text('$count', style: const TextStyle(color: PL.muted)),
            ],
          ),
        ),
      ),
    ),
  );
}

class _BuildTile extends StatelessWidget {
  final Car car;
  final BuildItem item;
  final bool indent; // sits on the line above (a piece of the V6)
  const _BuildTile({
    required this.car,
    required this.item,
    this.indent = false,
  });

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final ph = st.photosOfItem(car.id, item.id);
    final best = ph.where((p) => _isId(p)).firstOrNull ?? ph.firstOrNull;
    final unit = indent
        ? st.buildOf(car.id).where((x) => x.id == item.on).firstOrNull
        : null;
    return ListTile(
      contentPadding: EdgeInsets.only(left: indent ? 40 : 16, right: 16),
      onTap: () => openPage(context, PartRecordPage(car: car, itemId: item.id)),
      onLongPress: item.isFact ? null : () => quickPlace(context, car, item),
      leading: best == null
          ? Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: PL.surface2,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: PL.border),
              ),
              child: Icon(
                item.isFact
                    ? Icons.info_outline
                    : isUnitLine(item, st.buildOf(car.id))
                    ? systemIcons[unitSystem(item)] ?? Icons.settings
                    : systemIcons[item.system] ?? Icons.build_outlined,
                color: PL.muted,
              ),
            )
          : PhotoTile(best, size: 48),
      title: Text(unit == null ? item.name : '${item.name} · on ${unit.name}'),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (item.brand.isNotEmpty || item.number.isNotEmpty)
            Text(
              [
                if (item.brand.isNotEmpty) item.brand,
                if (item.number.isNotEmpty) item.number,
              ].join(' · '),
              style: const TextStyle(fontSize: 13, color: PL.text),
            ),
          const SizedBox(height: 4),
          if (item.isFact)
            const Text(
              'Fact',
              style: TextStyle(fontSize: 12.5, color: PL.yellow),
            )
          else
            PartBadges(item, photos: ph.length),
        ],
      ),
      isThreeLine: true,
      trailing: const Icon(Icons.chevron_right, color: PL.muted),
    );
  }
}

/// Colour of an installation status.
Color installColor(String s) => switch (s) {
  'Installed' => PL.green,
  'Spare' || 'Ordered' => PL.yellow,
  'Planned' || 'Not fitted' => PL.muted,
  _ => PL.orange,
};

/// The three independent attributes of a part, side by side:
/// installation, originality and verification (+ photo count).
class PartBadges extends StatelessWidget {
  final BuildItem b;
  final int photos;
  const PartBadges(this.b, {super.key, this.photos = 0});
  @override
  Widget build(BuildContext context) {
    final inst = b.installStatus;
    return Wrap(
      spacing: 10,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _badge(
          inst == 'Installed'
              ? Icons.check_circle_outline
              : Icons.circle_outlined,
          inst,
          installColor(inst),
        ),
        _badge(
          b.changed ? Icons.build_circle_outlined : Icons.verified_outlined,
          b.originality,
          originColor(b),
        ),
        _badge(
          b.confidence == 'Confirmed' ? Icons.task_alt : Icons.help_outline,
          b.confidence,
          confidenceColor(b.confidence),
        ),
        if (photos > 0) _badge(Icons.photo_outlined, '$photos', PL.muted),
      ],
    );
  }

  Widget _badge(IconData i, String t, Color c) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(i, size: 14, color: c),
      const SizedBox(width: 3),
      Text(t, style: TextStyle(fontSize: 12.5, color: c)),
    ],
  );
}

// ---------------- one item ----------------

/// Everything stored for a part, to save it again with a few changes.
Map<String, dynamic> buildData(BuildItem b) => {
  'unit': b.unit,
  'name': b.name,
  'number': b.number,
  'system': b.system,
  'maker': b.maker,
  'tags': b.tags,
  'origin': '',
  'confidence': b.confidence,
  'place': b.place,
  'fate': b.fate,
  'note': b.note,
  'photoRefs': b.photoRefs,
  'src': b.src,
  'ord': b.ord,
  'also': b.also,
  'brand': b.brand,
  'position': b.position,
  'fittedOn': b.fittedOn,
  'removedOn': b.removedOn,
  'catRef': b.catRef,
  'items': b.items,
  'kind': b.kind,
  'on': b.on,
};

/// Long press on a part: move it on or off the car without opening it.
Future<void> quickPlace(BuildContext context, Car car, BuildItem b) async {
  final st = StoreScope.of(context);
  final pick = await showModalBottomSheet<String>(
    context: context,
    builder: (c) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(title: Text(b.name, style: PL.heading(18))),
          for (final o in ['Fitted', ...buildFates])
            ListTile(
              leading: Icon(
                o == b.where || o == b.fate
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
              ),
              title: Text(o == 'Fitted' ? 'Fitted' : 'Off the car: $o'),
              onTap: () => Navigator.pop(c, o),
            ),
          if (b.place == 'Fitted')
            ListTile(
              leading: const Icon(Icons.swap_horiz),
              title: const Text('Replace with a new part…'),
              onTap: () => Navigator.pop(c, 'replace'),
            ),
        ],
      ),
    ),
  );
  if (pick == null || !context.mounted) return;
  if (pick == 'replace') {
    await replacePart(context, car, b);
    return;
  }
  st.saveBuild(car.id, {
    ...buildData(b),
    'place': pick == 'Fitted' ? 'Fitted' : 'Off the car',
    'fate': pick == 'Fitted' ? '' : pick,
  }, id: b.id);
}

/// The old part goes off the car (kept, for sale or gone) and a new line
/// opens for what replaced it, in the same system and unit.
///
/// Audit ARC-02: nothing is written until the new part is saved; then the
/// old and the new part are saved together. Cancel leaves both as they
/// were. Dates start unknown and confidence starts at the old record's,
/// never set by the Replace button itself. Returns true when saved.
Future<bool> replacePart(BuildContext context, Car car, BuildItem b) async {
  final fate = await showDialog<String>(
    context: context,
    builder: (d) => SimpleDialog(
      title: Text('Replace ${b.name}. What happens to the old one?'),
      children: [
        for (final f in buildFates.skip(1))
          SimpleDialogOption(
            onPressed: () => Navigator.pop(d, f),
            child: Text(f),
          ),
      ],
    ),
  );
  if (fate == null || !context.mounted) return false;
  final saved = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => BuildItemPage(
        car: car,
        replaces: (b, fate),
        preset: replacementPreset(b),
      ),
    ),
  );
  return saved == true;
}

/// Starting values for the part that replaces [b]: where it goes, not
/// what is known about it.
Map<String, dynamic> replacementPreset(BuildItem b) => {
  'unit': b.unit,
  'system': b.system,
  'also': b.also,
  'name': b.name,
  'place': 'Fitted',
  'confidence': b.confidence,
  'position': b.position,
};

/// The old part's record once it is replaced: off the car with [fate],
/// removed on [date] (as exact as known, may be '').
Map<String, dynamic> replacedOldData(BuildItem b, String fate, String date) => {
  ...buildData(b),
  'place': 'Off the car',
  'fate': fate,
  'removedOn': date,
  'note': [
    b.note,
    date.isEmpty ? 'Replaced.' : 'Replaced ${fmtD(date)}.',
  ].where((x) => x.isNotEmpty).join(' '),
};

class BuildItemPage extends StatefulWidget {
  final Car car;
  final BuildItem? item;
  final Map<String, dynamic>? preset; // starting values for a new part
  final (BuildItem, String)? replaces; // old part and its fate (ARC-02)
  const BuildItemPage({
    super.key,
    required this.car,
    this.item,
    this.preset,
    this.replaces,
  });
  @override
  State<BuildItemPage> createState() => _BuildItemPageState();
}

class _BuildItemPageState extends State<BuildItemPage> {
  late final b = widget.item;
  late final t =
      b ?? (widget.preset == null ? null : BuildItem('', widget.preset!));
  late final unit = TextEditingController(text: t?.unit ?? '');
  late final name = TextEditingController(text: t?.name ?? '');
  late final number = TextEditingController(text: t?.number ?? '');
  late final note = TextEditingController(text: t?.note ?? '');
  late final refs = TextEditingController(text: t?.photoRefs ?? '');
  late String? system = t?.system; // null = guessed from unit and name
  late final also = {...?t?.also};
  late String maker = t?.maker ?? 'Not known';
  late final Set<String> tags = {...?t?.tags};
  late String confidence = t?.confidence ?? 'Unknown';
  late String place = t?.place ?? 'Fitted';
  late String fate = t?.fate ?? '';
  late final brand = TextEditingController(text: t?.brand ?? '');
  late final position = TextEditingController(text: t?.position ?? '');
  late final catRef = TextEditingController(text: t?.catRef ?? '');
  late String fittedOn = t?.fittedOn ?? '';
  late String removedOn = t?.removedOn ?? '';

  /// The sub-level picked on this page ('' = none), or null: unchanged.
  String? folder;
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
    'system': system ?? systemOf(unit.text, name.text),
    'also': alsoToSave(also, system ?? systemOf(unit.text, name.text)),
    'maker': maker,
    'tags': [
      for (final t in buildTags)
        if (tags.contains(t)) t,
    ],
    'origin': '',
    'confidence': confidence,
    'place': place,
    'fate': place == 'Off the car' ? fate : '',
    'note': note.text.trim(),
    'photoRefs': refs.text.trim(),
    'src': b?.src ?? '',
    'ord': b?.ord ?? DateTime.now().millisecondsSinceEpoch,
    'brand': brand.text.trim(),
    'position': position.text.trim(),
    'fittedOn': fittedOn,
    'removedOn': removedOn,
    'catRef': catRef.text.trim(),
    // Read fresh: parts may have been fitted while this page was open.
    'items': _fresh?.items ?? b?.items ?? const <String>[],
    'kind': _fresh?.kind ?? t?.kind ?? '',
    'on': folder ?? _fresh?.on ?? t?.on ?? '',
  };

  BuildItem? get _fresh =>
      StoreScope.of(context)
          .buildOf(widget.car.id)
          .where((x) => x.id == id)
          .firstOrNull;

  /// Saves and returns the id (new items get one on first save). A
  /// replacement's first save writes the old part with it, in one batch.
  String _save(Store st) {
    final r = widget.replaces;
    if (r != null && id == null) {
      final (old, fate) = r;
      return id = st.replaceBuild(
        widget.car.id,
        old,
        replacedOldData(old, fate, fittedOn),
        _data,
      );
    }
    return id = st.saveBuild(widget.car.id, _data, id: id);
  }

  /// The line this part points at now: picked here, else as stored.
  String get _onNow => folder ?? _fresh?.on ?? t?.on ?? '';

  /// "Where it sits on the map": the main group, or a sub-level of it
  /// (owner 2026-12-18). A part fitted on a real part (a lens on a
  /// taillight housing) sits where that part is; it is moved from the
  /// part's page.
  Widget _whereOnMap(BuildContext context, Store st, String sys) {
    final groups = st.subLevelsOf(widget.car.id);
    final on = _onNow;
    final f = groups.where((g) => g.id == on).firstOrNull;
    final host = f == null && on.isNotEmpty
        ? st.buildOf(widget.car.id).where((x) => x.id == on).firstOrNull
        : null;
    if (host != null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(
          'Fitted on ${host.name}: it sits where that part is on the map.',
          style: const TextStyle(color: PL.muted),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        key: const Key('where-on-map'),
        onTap: () async {
          final r = await pickFolder(
            context,
            widget.car,
            sys,
            current: f?.id ?? '',
          );
          if (r == null || !mounted) return;
          setState(() {
            folder = r;
            final g = st
                .subLevelsOf(widget.car.id)
                .where((x) => x.id == r)
                .firstOrNull;
            if (g != null) system = g.system;
          });
        },
        child: InputDecorator(
          decoration: const InputDecoration(
            labelText: 'Where it sits on the map',
            suffixIcon: Icon(Icons.arrow_drop_down),
          ),
          child: Row(
            children: [
              Icon(
                f == null ? systemIcons[sys] : Icons.folder_outlined,
                size: 20,
                color: f == null ? PL.muted : PL.yellow,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  f == null ? '$sys (no sub-level)' : folderLabel(f, groups),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    unit.dispose();
    name.dispose();
    number.dispose();
    note.dispose();
    refs.dispose();
    brand.dispose();
    position.dispose();
    catRef.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = widget.car;
    final ph = id == null
        ? <CarPhoto>[]
        : st.byDate(st.photosOfItem(car.id, id!));
    final sys = system ?? systemOf(unit.text, name.text);
    final units = {
      for (final x in st.buildOf(car.id))
        if (x.unit.isNotEmpty && x.system == sys) x.unit,
    }.take(12).toList();
    final hasId = ph.any((p) => _isId(p));
    return Scaffold(
      appBar: AppBar(
        title: Text(b == null ? 'New part' : 'Part'),
        actions: [
          if (b != null && b!.place == 'Fitted')
            IconButton(
              tooltip: 'Replace with a new part',
              icon: const Icon(Icons.swap_horiz),
              onPressed: () async {
                if (await replacePart(context, car, b!) && context.mounted) {
                  Navigator.pop(context);
                }
              },
            ),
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
                final held = [
                  for (final i in st.items)
                    if (i.fitted && i.carId == car.id && i.slot == b!.id) i,
                ];
                if (held.isNotEmpty && context.mounted) {
                  final back = await showDialog<bool>(
                    context: context,
                    builder: (d) => AlertDialog(
                      title: Text(
                        '${held.map((i) => i.name).join(', ')} '
                        '${held.length == 1 ? 'is' : 'are'} fitted as this line',
                      ),
                      content: const Text(
                        'Was it fitted by mistake? Then it goes back to the '
                        'spares. Otherwise it stays fitted on the car, on no '
                        'line.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(d, false),
                          child: const Text('Stays fitted'),
                        ),
                        FilledButton(
                          key: const Key('back-to-spares'),
                          onPressed: () => Navigator.pop(d, true),
                          child: const Text('Back to spares'),
                        ),
                      ],
                    ),
                  );
                  if (back == null) return;
                  if (back) {
                    for (final i in held) {
                      await st.undoFit(i);
                    }
                  }
                }
                for (final p in ph) {
                  st.updatePhoto(car.id, p.id, {
                    'items': [...p.items]..remove(b!.id),
                  });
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
          if (widget.replaces case (final old, final fate)?)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                id == null
                    ? 'Replaces ${old.name}. When you save, the old one goes '
                          'off the car ($fate) and this one is fitted, '
                          'together. The old one\'s removal date is this '
                          'installation date. Leave without saving and '
                          'nothing changes.'
                    : 'Replaced ${old.name} (now off the car: $fate).',
                style: const TextStyle(color: PL.yellow),
              ),
            ),
          tf(name, 'Part', autofocus: t == null),
          const Text('System'),
          const SizedBox(height: 6),
          ChoiceRow(
            systems,
            sys,
            (v) => setState(() {
              system = v;
              // A sub-level belongs to one main group.
              final f = st
                  .subLevelsOf(car.id)
                  .where((g) => g.id == _onNow)
                  .firstOrNull;
              if (f != null && f.system != v) folder = '';
            }),
          ),
          AlsoInSystems(
            main: sys,
            also: also,
            onChanged: () => setState(() {}),
          ),
          _whereOnMap(context, st, sys),
          tf(
            unit,
            'Detail (optional)',
            help: 'e.g. Engine: 2.8 V6, Front axle',
          ),
          if (units.isNotEmpty)
            ChoiceRow(units, unit.text, (u) => setState(() => unit.text = u)),
          tf(number, 'Casting / part numbers', lines: 2),
          tf(brand, 'Manufacturer (optional)', help: 'e.g. Bilstein, Porsche'),
          tf(position, 'Position (optional)', help: 'e.g. Front left'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, value, set) in [
                ('Installed', fittedOn, (String v) => fittedOn = v),
                ('Removed', removedOn, (String v) => removedOn = v),
              ])
                InputChip(
                  avatar: const Icon(Icons.event, size: 16),
                  label: Text(
                    value.isEmpty ? '$label: no date' : '$label ${fmtD(value)}',
                  ),
                  onPressed: () async {
                    final p = await pickHistDate(
                      context,
                      value,
                      title: label == 'Installed'
                          ? 'When was it installed?'
                          : 'When was it removed?',
                    );
                    if (p != null) setState(() => set(p));
                  },
                  onDeleted: value.isEmpty
                      ? null
                      : () => setState(() => set('')),
                ),
            ],
          ),
          const SizedBox(height: 8),
          tf(
            catRef,
            'Catalogue reference (optional)',
            help: 'e.g. PET 104-05 item 12, or a link',
          ),
          const Text('Originality'),
          const SizedBox(height: 6),
          ChoiceRow(
            buildMakers,
            maker,
            (v) => setState(() => maker = v),
            labels: makerLabels,
          ),
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text(
              "Factory original: the car's own factory part. OEM replacement: "
              "a maker's part, but not the one the car came with (e.g. a used "
              'Porsche motor).',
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
          const Text('Verification'),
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
          const Text('Status'),
          const SizedBox(height: 6),
          ChoiceRow(
            key: const Key('part-status'),
            lineStatuses,
            partStatusOf(place, fate),
            (v) => setState(() {
              final (p, f) = placeFateOf(v, fate);
              place = p;
              fate = f;
            }),
          ),
          if (_statusHelp[partStatusOf(place, fate)] case final h?)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                h,
                style: const TextStyle(color: PL.muted, fontSize: 12),
              ),
            ),
          if (partStatusOf(place, fate) == 'Taken off') ...[
            const Text('What happens to it'),
            const SizedBox(height: 6),
            ChoiceRow(
              key: const Key('taken-off-fate'),
              takenOffFates.keys.toList(),
              takenOffFates.containsKey(fate) ? fate : '',
              (v) => setState(() => fate = v),
              labels: takenOffFates,
            ),
          ],
          tf(note, 'What it is / notes', lines: 4),
          tf(
            refs,
            'Photo files elsewhere',
            help: 'File names on your computer, e.g. V6/20250521_120630.jpg',
            lines: 2,
          ),
          if (id != null)
            ..._fitted(
              context,
              st,
              car,
              id!,
              // The form holds the line's state: change it here and save,
              // or Save would write the old state back.
              onCar: () {
                setState(() {
                  place = 'Fitted';
                  fate = '';
                });
                _save(st);
              },
            ),
          SectionTitle(
            'Photos (${ph.length})',
            trailing: ph.length > 1 ? const PhotoOrderButton() : null,
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (i, p) in ph.indexed)
                PhotoTile(
                  p,
                  onTap: () => openCarPhotos(context, car, ph, index: i),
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
              Navigator.pop(context, true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

/// The physical parts fitted in build sheet position [id] (ADR-1): the
/// position says what the car has; the item is the object in it.
List<Widget> _fitted(
  BuildContext context,
  Store st,
  Car car,
  String id, {
  required VoidCallback onCar,
}) {
  final pos = st.buildOf(car.id).where((b) => b.id == id).firstOrNull;
  if (pos == null || !pos.isPart) return const [];
  final here = [
    for (final i in st.items)
      if (pos.items.contains(i.id) || (i.fitted && i.slot == id)) i,
  ];
  return [
    SectionTitle('Physical part (${here.length})'),
    for (final i in here) ...[
      ItemTile(i),
      // Marked fitted (or removed) while the line is off the car
      // (owner 2026-12-17).
      for (final m in stateMismatches([pos], [i]))
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'This part is ${m.label}.',
                style: const TextStyle(color: PL.orange),
              ),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(
                    key: Key('make-spare-${i.id}'),
                    onPressed: () => st.spareOnLine(i, car.id, pos),
                    child: const Text('Make it a spare'),
                  ),
                  if (!m.removed)
                    OutlinedButton(
                      key: Key('on-car-${i.id}'),
                      onPressed: onCar,
                      child: const Text('It\'s on the car'),
                    ),
                ],
              ),
            ],
          ),
        ),
      if (!i.fitted)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            key: Key('unlink-${i.id}'),
            icon: const Icon(Icons.link_off, size: 18),
            label: const Text('Unlink'),
            onPressed: () => st.unlinkSpare(i, car.id, pos),
          ),
        ),
    ],
    if (pos.place != 'Fitted')
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const Key('link-spare'),
          icon: const Icon(Icons.link),
          label: const Text('Link a spare I have…'),
          onPressed: () async {
            final g = await pickStockGroupFor(context, st, car, pos);
            if (g == null || !context.mounted) return;
            var pick = [g.first];
            if (g.length > 1) {
              final all = await showDialog<bool>(
                context: context,
                builder: (d) => AlertDialog(
                  title: Text('Link all ${g.length}?'),
                  content: Text(
                    '${groupName(g)}: ${g.length} identical spares are not '
                    'on this line yet.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(d, false),
                      child: const Text('Just one'),
                    ),
                    FilledButton(
                      key: const Key('link-all'),
                      onPressed: () => Navigator.pop(d, true),
                      child: Text('All ${g.length}'),
                    ),
                  ],
                ),
              );
              if (all == null || !context.mounted) return;
              if (all) pick = g;
            }
            for (final i in pick) {
              await st.linkSpare(i, car.id, pos);
            }
          },
        ),
      ),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        icon: const Icon(Icons.build_circle_outlined),
        label: const Text('Fit a part I have…'),
        onPressed: () async {
          final stock = [
            for (final i in st.items)
              if (i.inStock && (i.carId.isEmpty || i.carId == car.id)) i,
            ...looseOnCar(st, car.id),
          ];
          if (stock.isEmpty) {
            return snack(
              context,
              'No part in stock for this car or the workshop. Make parts '
              'from a purchase first, or add one in Garage › Parts.',
            );
          }
          final i = await pickStockFor(context, st, car, pos, fittedToo: true);
          if (i == null || !context.mounted) return;
          // Already fitted: only file it under this line, keep its dates.
          if (i.fitted) {
            await st.fileFittedOn(i, car.id, pos);
            return;
          }
          final w = await askWhen(context, st, i, 'When was it fitted?');
          if (w == null || !context.mounted) return;
          await st.fitItem(i, car.id, pos, date: w);
        },
      ),
    ),
  ];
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
class PhotoInbox extends StatefulWidget {
  final Car car;
  final String? tagFor;
  final String tagName;

  /// [tagFor] is a physical item (a spare), filed under the photo's parts.
  final bool tagPart;
  const PhotoInbox({
    super.key,
    required this.car,
    this.tagFor,
    this.tagName = '',
    this.tagPart = false,
  });

  @override
  State<PhotoInbox> createState() => _PhotoInboxState();
}

class _PhotoInboxState extends State<PhotoInbox> {
  /// Photos per row, 3 or 2; kept while the app runs (owner 2026-12-15:
  /// four in a row were too small to tell photos apart).
  static int cols = 3;

  Car get car => widget.car;
  String? get tagFor => widget.tagFor;

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final all = st.photosOf(car.id);
    final list = tagFor == null ? all.where((p) => p.inInbox).toList() : all;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          tagFor == null ? 'Photo inbox' : 'Add photos: ${widget.tagName}',
        ),
        actions: [
          IconButton(
            key: const Key('grid-size'),
            tooltip: cols == 3 ? 'Bigger photos' : 'More photos',
            icon: Icon(
              cols == 3 ? Icons.grid_view_outlined : Icons.apps_outlined,
            ),
            onPressed: () => setState(() => cols = cols == 3 ? 2 : 3),
          ),
        ],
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
          : LayoutBuilder(
              builder: (context, box) {
                final size = (box.maxWidth - 24 - 8 * (cols - 1)) / cols;
                return GridView.count(
                  padding: const EdgeInsets.all(12),
                  crossAxisCount: cols,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  children: [
                    for (final (n, p) in list.indexed)
                      Stack(
                        children: [
                          PhotoTile(
                            p,
                            size: size,
                            onTap: () {
                              if (tagFor == null) {
                                openCarPhotos(context, car, list, index: n);
                              } else {
                                _toggle(
                                  st,
                                  car,
                                  p,
                                  tagFor!,
                                  part: widget.tagPart,
                                );
                              }
                            },
                          ),
                          if (tagFor != null &&
                              (widget.tagPart ? p.parts : p.items).contains(
                                tagFor,
                              ))
                            const Positioned(
                              right: 4,
                              top: 4,
                              child: Icon(Icons.check_circle, color: PL.green),
                            ),
                        ],
                      ),
                  ],
                );
              },
            ),
    );
  }
}

void _toggle(Store st, Car car, CarPhoto p, String item, {bool part = false}) {
  final ids = [...(part ? p.parts : p.items)];
  ids.contains(item) ? ids.remove(item) : ids.add(item);
  st.updatePhoto(car.id, p.id, {part ? 'parts' : 'items': ids});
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
  late String system = widget.photo.system;
  late final also = {...widget.photo.also};
  late final caption = TextEditingController(text: widget.photo.caption);
  late final partNo = TextEditingController(text: widget.photo.partNo);
  late final note = TextEditingController(text: widget.photo.note);
  late final items = {...widget.photo.items};
  late final parts = {...widget.photo.parts};
  late final roles = {...widget.photo.roles};

  /// The taken date picked on this page, or null when not changed here.
  /// Unchanged, the stored date is kept: "Replace with original" can read
  /// a date while this page is open, and Save must not wipe it (owner UAT
  /// 2026-12-11: the date showed only after a few uploads).
  String? takenSet;
  late bool leaveOut = widget.photo.leaveOut;
  late bool done = widget.photo.done;

  /// Work done records showing this photo (kept on the job, owner
  /// 2026-12-11: a photo belongs to a part, a work, or both).
  Set<String>? _jobs, _jobsBefore;
  Set<String> _jobsOf(Store st) => _jobs ??= {
    ...(_jobsBefore = {
      for (final j in st.jobsOf(widget.car.id))
        if (j.photos.contains(widget.photo.id)) j.id,
    }),
  };
  String q = '';

  void _save(Store st) {
    final p = widget.photo;
    // Only what this page edits; leaveOut only when switched here (BD-03).
    st.updatePhoto(widget.car.id, p.id, {
      'role': role,
      'system': system,
      'also': alsoToSave(also, system),
      'caption': caption.text.trim(),
      'items': items.toList(),
      'parts': parts.toList(),
      // Only parts still tagged keep a purpose of their own.
      'roles': {
        for (final e in roles.entries)
          if ((items.contains(e.key) || parts.contains(e.key)) &&
              e.value != role)
            e.key: e.value,
      },
      if (takenSet != null) 'taken': takenSet,
      'partNo': partNo.text.trim(),
      'note': note.text.trim(),
      if (leaveOut != p.leaveOut)
        'leaveOut': leaveOut ? true : FieldValue.delete(),
      if (done != p.done) 'done': done ? true : FieldValue.delete(),
    });
    final jobs = _jobsOf(st), before = _jobsBefore ?? const <String>{};
    for (final id in {...jobs, ...before}) {
      final on = jobs.contains(id);
      if (on == before.contains(id)) continue;
      st.setJobPhoto(widget.car.id, id, p.id, on);
      final t = st
          .jobsOf(widget.car.id)
          .where((j) => j.id == id)
          .firstOrNull
          ?.title;
      st.logChange(
        widget.car.id,
        on
            ? 'Photo linked to Work done "${t ?? ''}"'
            : 'Photo taken off Work done "${t ?? ''}"',
        group: 'Photos',
      );
    }
    if (leaveOut != p.leaveOut) {
      final what = caption.text.trim().isEmpty
          ? 'a photo of ${fmtD(p.tarih)}'
          : 'photo "${caption.text.trim()}"';
      st.logChange(
        widget.car.id,
        leaveOut
            ? 'Left $what out of presentation'
            : 'Put $what back in presentation',
        group: 'Photos',
      );
    }
  }

  @override
  void dispose() {
    caption.dispose();
    partNo.dispose();
    note.dispose();
    super.dispose();
  }

  /// The purpose for one tagged part: the photo's own unless changed.
  Widget _rolePick(String id) => Padding(
    padding: const EdgeInsets.fromLTRB(56, 0, 16, 8),
    child: DropdownButtonFormField<String>(
      key: ValueKey('$id/$role'),
      initialValue: roles[id] ?? '',
      isDense: true,
      decoration: const InputDecoration(
        labelText: 'Purpose for this part',
        isDense: true,
      ),
      items: [
        DropdownMenuItem(value: '', child: Text('Same as the photo ($role)')),
        for (final r in photoRoles) DropdownMenuItem(value: r, child: Text(r)),
      ],
      onChanged: (v) => setState(
        () => v == null || v.isEmpty ? roles.remove(id) : roles[id] = v,
      ),
    ),
  );

  /// The Work done records this photo shows, with Link and remove.
  List<Widget> _workDone(Store st) {
    final jobs = _jobsOf(st);
    final all = st.jobsOf(widget.car.id);
    return [
      SectionTitle(
        'Work done (${jobs.length})',
        trailing: TextButton.icon(
          key: const ValueKey('photo-link-job'),
          icon: const Icon(Icons.add_link),
          label: const Text('Link'),
          onPressed: () async {
            final id = await pickJobFor(context, all, already: jobs);
            if (id != null) setState(() => jobs.add(id));
          },
        ),
      ),
      if (jobs.isEmpty)
        const Text(
          'Not linked to any Work done.',
          style: TextStyle(color: PL.muted, fontSize: 12),
        ),
      Wrap(
        spacing: 6,
        children: [
          for (final id in jobs)
            InputChip(
              key: ValueKey('photo-job-$id'),
              label: Text(
                all.where((j) => j.id == id).firstOrNull?.title ??
                    '(removed work)',
              ),
              onDeleted: () => setState(() => jobs.remove(id)),
            ),
        ],
      ),
    ];
  }

  /// Groups of identical pieces opened to tick pieces one by one.
  final openGroups = <String>{};

  /// Physical parts (inventory items) of this car or the workshop. The
  /// search box above filters this list too, and identical pieces show as
  /// one line "Name × n" (owner 2026-12-15: no search for physical parts;
  /// 14" Rim #1..#4 listed one by one).
  List<Widget> _physical(Store st) {
    final mine = st.items
        .where((i) => i.carId == widget.car.id || parts.contains(i.id))
        .toList();
    final gone = [
      for (final id in parts)
        if (st.item(id) == null) id,
    ];
    if (mine.isEmpty && gone.isEmpty) return const [];
    bool hit(Item i) =>
        q.isEmpty ||
        '${i.name} ${i.partNo} ${i.brand} ${i.state}'.toLowerCase().contains(q);
    final groups = groupItems(mine);
    final shown = [
      // Groups with a tagged piece first, then the rest that match.
      ...groups.where((g) => g.any((i) => parts.contains(i.id))),
      ...groups.where((g) => !g.any((i) => parts.contains(i.id)) && g.any(hit)),
    ];
    Widget piece(Item i, {bool indent = false}) => Column(
      children: [
        CheckboxListTile(
          key: ValueKey('photo-item-${i.id}'),
          contentPadding: EdgeInsets.only(left: indent ? 32 : 16, right: 16),
          value: parts.contains(i.id),
          title: Text(i.name),
          subtitle: Text(
            [i.partNo, i.state].where((x) => x.isNotEmpty).join(' · '),
          ),
          onChanged: (v) =>
              setState(() => v == true ? parts.add(i.id) : parts.remove(i.id)),
        ),
        if (parts.contains(i.id)) _rolePick(i.id),
      ],
    );
    return [
      SectionTitle('Physical parts in this photo (${parts.length})'),
      for (final id in gone)
        CheckboxListTile(
          key: ValueKey('photo-gone-$id'),
          value: true,
          title: const Text('A part that is no longer recorded'),
          subtitle: const Text('Untick and save to clear this old link'),
          onChanged: (_) => setState(() => parts.remove(id)),
        ),
      if (shown.isEmpty && mine.isNotEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            'No physical part matches "$q".',
            style: const TextStyle(color: PL.muted, fontSize: 12),
          ),
        ),
      for (final g in shown)
        if (g.length == 1) piece(g.single) else _pieceGroup(g, piece),
    ];
  }

  /// One line for identical pieces: its box tags or untags them all, the
  /// arrow opens the pieces to tick one by one.
  Widget _pieceGroup(List<Item> g, Widget Function(Item, {bool indent}) piece) {
    final key = itemGroupKey(g.first);
    final n = g.where((i) => parts.contains(i.id)).length;
    final open = openGroups.contains(key);
    final first = g.first;
    return Column(
      children: [
        ListTile(
          key: ValueKey('photo-group-$key'),
          leading: Checkbox(
            tristate: true,
            value: n == 0 ? false : (n == g.length ? true : null),
            onChanged: (_) => setState(() {
              if (n == g.length) {
                parts.removeAll(g.map((i) => i.id));
              } else {
                parts.addAll(g.map((i) => i.id));
              }
            }),
          ),
          title: Text('${groupName(g)} × ${g.length}'),
          subtitle: Text(
            [
              first.partNo,
              groupCounts(g),
              if (n > 0) '$n in this photo',
            ].where((x) => x.isNotEmpty).join(' · '),
          ),
          trailing: Icon(open ? Icons.expand_less : Icons.expand_more),
          onTap: () => setState(
            () => open ? openGroups.remove(key) : openGroups.add(key),
          ),
        ),
        if (open)
          for (final i in g) piece(i, indent: true),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final p = widget.photo;
    // The picture as it is now: cropped or turned since this page opened.
    final now =
        st.photosOf(widget.car.id).where((x) => x.id == p.id).firstOrNull ?? p;
    final build = st.buildAllOf(widget.car.id);
    final taken = takenSet ?? now.taken;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          taken.isNotEmpty
              ? 'Taken ${fmtD(taken)}'
              : 'Uploaded ${fmtD(p.tarih)}',
        ),
        actions: [
          IconButton(
            tooltip: 'Crop and rotate',
            icon: const Icon(Icons.crop_rotate),
            onPressed: () => editCarPhoto(context, st, widget.car, now),
          ),
          if (now.edited)
            IconButton(
              tooltip: 'Undo crop and rotate',
              icon: const Icon(Icons.undo),
              onPressed: () => undoPhotoEdit(context, st, widget.car, now),
            ),
          IconButton(
            tooltip: 'Replace with original (full quality)',
            icon: const Icon(Icons.high_quality_outlined),
            onPressed: () => replaceCarPhoto(context, st, widget.car, now),
          ),
          IconButton(
            tooltip: 'Delete photo',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (await deleteCarPhoto(context, st, widget.car, now) &&
                  context.mounted) {
                Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Tooltip(
            message: 'Full screen',
            child: GestureDetector(
              onTap: () =>
                  openCarPhotos(context, widget.car, [now], details: false),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 520),
                child: NetPhoto(imageUrl: now.url, fit: BoxFit.contain),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              InputChip(
                avatar: const Icon(Icons.photo_camera_outlined, size: 16),
                label: Text(
                  taken.isEmpty ? 'Taken: not known' : 'Taken ${fmtD(taken)}',
                ),
                onPressed: () async {
                  final d = await pickHistDate(
                    context,
                    taken,
                    title: 'When was it taken?',
                    auto: (
                      'Read from the photo file',
                      () => readTakenDate(context, now),
                    ),
                  );
                  if (d != null) setState(() => takenSet = d);
                },
              ),
              Text(
                'Uploaded ${fmtD(p.tarih)}',
                style: const TextStyle(color: PL.muted, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text('Purpose'),
          const SizedBox(height: 6),
          ChoiceRow(photoRoles, role, (v) => setState(() => role = v)),
          const Text('System'),
          const SizedBox(height: 6),
          ChoiceRow(systems, system, (v) => setState(() => system = v)),
          AlsoInSystems(
            main: system,
            also: also,
            onChanged: () => setState(() {}),
          ),
          tf(caption, 'Caption', help: 'e.g. engine mounts'),
          tf(partNo, 'Part number', help: 'as stamped or on the label'),
          tf(note, 'Notes'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: leaveOut,
            title: const Text('Leave out of presentation'),
            subtitle: const Text(
              'For a plate, a face or anything private in the picture. '
              'The photo stays in the gallery and records; only '
              'presentation mode skips it.',
            ),
            onChanged: (v) => setState(() => leaveOut = v),
          ),
          SwitchListTile(
            key: const ValueKey('photo-done'),
            contentPadding: EdgeInsets.zero,
            value: done,
            title: const Text('Done (sorted)'),
            subtitle: const Text(
              'Takes it off the gallery\'s To sort list. A photo linked to '
              'a part or a Work done counts as sorted anyway.',
            ),
            onChanged: (v) => setState(() => done = v),
          ),
          ..._workDone(st),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('photo-part-search'),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Find a part to tag (both lists)',
              isDense: true,
            ),
            onChanged: (v) => setState(() => q = v.toLowerCase()),
          ),
          SectionTitle('Parts in this photo (${items.length})'),
          for (final b in [
            ...build.where((b) => items.contains(b.id)),
            ...build.where(
              (b) =>
                  !items.contains(b.id) &&
                  (q.isEmpty
                      ? system.isEmpty || b.inSystem(system)
                      : '${b.name} ${b.unit} ${b.number}'
                            .toLowerCase()
                            .contains(q)),
            ),
          ])
            Column(
              children: [
                CheckboxListTile(
                  value: items.contains(b.id),
                  title: Text(b.name),
                  subtitle: Text(b.unit),
                  onChanged: (v) => setState(
                    () => v == true ? items.add(b.id) : items.remove(b.id),
                  ),
                ),
                if (items.contains(b.id)) _rolePick(b.id),
              ],
            ),
          if (build.isEmpty)
            const Empty('No build sheet items yet to tag this photo with.'),
          ..._physical(st),
        ],
      ),
      // Save stays in reach however long the list of parts is (owner UAT
      // 2026-12-11: it was at the end of the list, behind the phone's bar).
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: FilledButton(
            key: const ValueKey('photo-page-save'),
            onPressed: () {
              _save(st);
              Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ),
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
  void dispose() {
    text.dispose();
    unit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final rows = parseBuildTable(text.text, unit: unit.text.trim());
    final units = {for (final r in rows) r['unit'] as String}.toList();
    final unclear = rows.where((r) => r[unclearKey] == true).length;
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
          if (unclear > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '$unclear row${unclear == 1 ? '' : 's'} had a status the app '
                'did not understand and will be set to Fitted (marked below, '
                'and the text is kept in the note). Check them after adding.',
                style: const TextStyle(color: PL.yellow),
              ),
            ),
          for (final r in rows.take(30))
            ListTile(
              dense: true,
              leading: r[unclearKey] == true
                  ? const Icon(Icons.help_outline, color: PL.yellow)
                  : null,
              title: Text('${r['name']}'),
              subtitle: Text(
                [
                  r['number'],
                  r['origin'],
                  r['confidence'],
                  r['fate'] ?? r['place'],
                ].where((x) => x != null && '$x'.isNotEmpty).join(' · '),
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

/// A line under the Status row saying what the choice means.
const _statusHelp = {
  'Bought, waiting to fit': 'Bought (or taken off) and going on this car.',
  'Spare (keep)': 'Kept for later, no plan to fit it now.',
  'Taken off': 'An old part that came off the car.',
  "Car doesn't have it":
      'Not a part, a note that the car has none (e.g. an option it never '
      'had). It is not shown as a part on the map.',
};
