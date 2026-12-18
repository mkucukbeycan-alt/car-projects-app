// One part's record: its photo and identity on top, then the facts
// (system, maker, position, dates, factory and current configuration),
// then its photo evidence, work history and catalogue reference.
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../format.dart';
import '../models.dart';
import '../net_photo.dart';
import '../store.dart';
import '../sub_levels.dart';
import '../systems.dart';
import '../theme.dart';
import '../widgets.dart';
import 'build_sheet.dart';
import '../tidy_parts.dart';
import 'car_photos.dart';
import 'references.dart';
import 'ask_ai.dart';

/// Work and changes that name this part: the automatic history, notes and
/// jobs, newest first. Costs are left out.
List<(String, String, String)> partHistory(Store st, Car car, BuildItem b) {
  final n = b.name.toLowerCase();
  if (n.isEmpty) return const [];
  final out = <(String, String, String)>[];
  for (final x in st.notesOf(car.id)) {
    final t = '${x.title} ${x.outcome}'.toLowerCase();
    if (t.contains(n)) out.add((x.tarih, x.kind, x.title));
  }
  for (final j in st.jobsOf(car.id)) {
    final t = [
      j.title,
      j.note,
      for (final l in j.lines) l.item,
    ].join(' ').toLowerCase();
    if (t.contains(n)) out.add((j.tarih, 'Job', j.title));
  }
  out.sort((a, b) => b.$1.compareTo(a.$1));
  return out;
}

class PartRecordPage extends StatelessWidget {
  final Car car;
  final String itemId;
  const PartRecordPage({super.key, required this.car, required this.itemId});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final b = st.buildOf(car.id).where((x) => x.id == itemId).firstOrNull;
    if (b == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This part was removed.')),
      );
    }
    final ph = st.photosOfItem(car.id, b.id);
    final cover =
        ph
            .where(
              (p) =>
                  p.role == 'Part identification' ||
                  p.role == 'Installation proof',
            )
            .firstOrNull ??
        ph.firstOrNull;
    final hist = partHistory(st, car, b);
    final refs = referencesOf(st, car.id, partId: b.id);
    final lines = st.buildOf(car.id);
    final unit = lines.where((x) => x.id == b.on).firstOrNull;
    final groups = st.subLevelsOf(car.id);
    // The sub-level it is filed in: its own, or its unit's.
    final folder =
        folderOf(b, groups) ?? (unit == null ? null : folderOf(unit, groups));
    final onIt = linesOn(b.id, lines);
    final pieces = onIt.where((x) => !x.isFact).toList();
    final idFacts = onIt.where((x) => x.isFact).toList();
    final facts = <(String, String)>[
      if (b.isFact) ('Kind', 'A fact, not a part'),
      if (unit != null) (b.isFact ? 'About' : 'Fitted on', unit.name),
      if (folder != null) ('Sits in', folderLabel(folder, groups)),
      (
        'System',
        [b.system, if (b.subcomponent.isNotEmpty) b.subcomponent].join(' / '),
      ),
      if (b.also.isNotEmpty) ('Also in', b.also.join(', ')),
      if (b.unit.isNotEmpty) ('Detail', b.unit),
      if (b.brand.isNotEmpty) ('Manufacturer', b.brand),
      if (b.position.isNotEmpty) ('Position', b.position),
      if (b.fittedOn.isNotEmpty) ('Installation date', fmtD(b.fittedOn)),
      if (b.removedOn.isNotEmpty) ('Removal date', fmtD(b.removedOn)),
      if (!b.isFact) ('Originality', b.originality),
      if (!b.isFact) ('Status', b.status),
      ('Verification', b.confidence),
      if (b.catRef.isNotEmpty) ('Catalogue', b.catRef),
      for (final i in st.items.where((i) => b.items.contains(i.id)))
        (
          'Physical part',
          [i.name, if (i.partNo.isNotEmpty) i.partNo, i.state].join(' · '),
        ),
    ];
    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          b.name,
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            height: 1.15,
          ),
        ),
        if (b.brand.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(b.brand, style: const TextStyle(color: PL.muted, fontSize: 15)),
        ],
        if (b.number.isNotEmpty) ...[
          const SizedBox(height: 6),
          SelectableText(
            b.number,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ],
        const SizedBox(height: 8),
        if (b.isFact)
          const Row(
            children: [
              Icon(Icons.info_outline, size: 16, color: PL.yellow),
              SizedBox(width: 4),
              Text('Fact about the car', style: TextStyle(color: PL.yellow)),
            ],
          )
        else
          PartBadges(b),
        if (unit != null) ...[
          const SizedBox(height: 6),
          InkWell(
            onTap: () =>
                openPage(context, PartRecordPage(car: car, itemId: unit.id)),
            child: Text(
              '${b.isFact ? 'About' : 'On'} ${unit.name}',
              style: const TextStyle(
                color: PL.yellow,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        ],
      ],
    );
    final picture = ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AspectRatio(
        aspectRatio: 4 / 3,
        child: cover == null
            ? Container(
                color: PL.surface,
                child: InkWell(
                  onTap: () => addPartPhoto(
                    context,
                    st,
                    car,
                    b,
                    role: 'Part identification',
                  ),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.add_a_photo_outlined,
                        size: 36,
                        color: PL.muted,
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Add a photo of this part',
                        style: TextStyle(color: PL.muted),
                      ),
                    ],
                  ),
                ),
              )
            : InkWell(
                onTap: () =>
                    openPage(context, PhotoPage(car: car, photo: cover)),
                child: NetPhoto(imageUrl: cover.url, fit: BoxFit.cover),
              ),
      ),
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Component record'),
        actions: [
          IconButton(
            tooltip: 'Ask an AI about this part',
            icon: const Icon(Icons.auto_awesome),
            onPressed: () => openPage(
              context,
              AskAiPage(
                car: car,
                system: b.system,
                from: b.name,
                part: b.id,
                focus: [
                  'Part: ${b.unit.isEmpty || b.unit == b.name ? b.name : '${b.unit}: ${b.name}'}',
                  if (b.number.isNotEmpty) 'Number: ${b.number}',
                  if (b.brand.isNotEmpty) 'Brand: ${b.brand}',
                  'Where: ${b.installStatus}${b.fate.isEmpty ? '' : ', ${b.fate}'}',
                  if (b.note.isNotEmpty) 'Note: ${b.note}',
                ].join('\n'),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () =>
                openPage(context, BuildItemPage(car: car, item: b)),
          ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'on') await pickUnitFor(context, st, car, b);
              // Off its unit, it stays in the sub-level the unit is in.
              if (v == 'off-unit') {
                st.setBuildOn(car.id, b, folder?.id ?? '');
              }
              if (v == 'fact') st.setBuildFact(car.id, b, !b.isFact);
              if (v == 'merge' && context.mounted) {
                await pickMergeInto(context, st, car, b);
              }
              if (v == 'replace' && context.mounted) {
                await replacePart(context, car, b);
              }
              if (v == 'move' && context.mounted) {
                await quickPlace(context, car, b);
              }
            },
            itemBuilder: (c) => [
              if (b.place == 'Fitted' && !b.isFact)
                const PopupMenuItem(
                  value: 'replace',
                  child: Text('Replace with a new part'),
                ),
              if (!b.isFact)
                const PopupMenuItem(
                  value: 'move',
                  child: Text('Change installation status'),
                ),
              PopupMenuItem(
                value: 'on',
                child: Text(
                  b.isFact
                      ? 'Say which part it is about…'
                      : unit == null
                      ? 'Fit onto an engine or other unit…'
                      : 'Move to another unit…',
                ),
              ),
              if (unit != null)
                PopupMenuItem(
                  value: 'off-unit',
                  child: Text(
                    b.isFact
                        ? 'About the whole car'
                        : 'Not on ${unit.name} (stays on the car)',
                  ),
                ),
              const PopupMenuItem(
                value: 'merge',
                child: Text('Same part as another line: merge…'),
              ),
              PopupMenuItem(
                value: 'fact',
                child: Text(
                  b.isFact
                      ? 'It is a part, not a fact'
                      : 'It is a fact, not a part',
                ),
              ),
            ],
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              LayoutBuilder(
                builder: (context, box) => box.maxWidth < 560
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [picture, const SizedBox(height: 14), head],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(flex: 9, child: picture),
                          const SizedBox(width: 18),
                          Expanded(flex: 11, child: head),
                        ],
                      ),
              ),
              const Divider(height: 32),
              for (final (k, v) in facts)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 140,
                        child: Text(k, style: const TextStyle(color: PL.muted)),
                      ),
                      Expanded(child: Text(v, textAlign: TextAlign.right)),
                    ],
                  ),
                ),
              for (final (title, list) in [
                ('On it (${pieces.length})', pieces),
                ('Facts about it (${idFacts.length})', idFacts),
              ])
                if (list.isNotEmpty) ...[
                  const Divider(height: 28),
                  Text(title, style: const TextStyle(color: PL.muted)),
                  for (final x in list)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: Icon(
                        x.isFact ? Icons.info_outline : Icons.build_outlined,
                        color: PL.muted,
                      ),
                      title: Text(x.name),
                      subtitle: Text(
                        [
                          x.number,
                          if (!x.isFact) x.status,
                        ].where((t) => t.isNotEmpty).join(' · '),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => openPage(
                        context,
                        PartRecordPage(car: car, itemId: x.id),
                      ),
                    ),
                ],
              if (b.note.isNotEmpty) ...[
                const Divider(height: 28),
                const Text('Notes', style: TextStyle(color: PL.muted)),
                const SizedBox(height: 6),
                Text(b.note),
              ],
              // Renders, internet pictures and web pages tagged to this
              // part: apart from its own photos (owner 2026-12-17).
              const Divider(height: 28),
              Text(
                refs.isEmpty
                    ? 'References'
                    : 'References (${refs.length}) · not photos of this car',
                style: const TextStyle(color: PL.muted),
              ),
              const SizedBox(height: 4),
              ReferencesList(car: car, items: refs, partId: b.id),
              const Divider(height: 32),
              Row(
                children: [
                  for (final (i, (icon, label, go)) in [
                    (
                      Icons.photo_camera_outlined,
                      'Photo evidence (${ph.length})',
                      () => _photos(context, st, b),
                    ),
                    (
                      Icons.history,
                      'Work history (${hist.length})',
                      () => _history(context, hist),
                    ),
                    (
                      Icons.menu_book_outlined,
                      'Catalog reference',
                      () => _catalog(context, b),
                    ),
                  ].indexed) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(
                      child: Material(
                        color: PL.surface,
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: go,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 16,
                              horizontal: 6,
                            ),
                            child: Column(
                              children: [
                                Icon(icon, color: PL.yellow),
                                const SizedBox(height: 8),
                                Text(
                                  label,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 13.5),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _photos(BuildContext context, Store st, BuildItem b) => openPage(
    context,
    Scaffold(
      appBar: AppBar(
        title: Text('Photos · ${b.name}'),
        actions: const [PhotoOrderButton()],
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_a_photo_outlined),
        label: const Text('Add photo'),
        onPressed: () =>
            addPartPhoto(context, st, car, b, role: 'Installation proof'),
      ),
      body: ListenableBuilder(
        listenable: st,
        builder: (context, _) {
          final ph = st.byDate(st.photosOfItem(car.id, b.id));
          if (ph.isEmpty) {
            return const Empty('No photos of this part yet.');
          }
          return GridView.extent(
            maxCrossAxisExtent: 180,
            padding: const EdgeInsets.all(12),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            children: [
              for (final (i, p) in ph.indexed)
                PhotoTile(
                  p,
                  size: 180,
                  onTap: () => openCarPhotos(context, car, ph, index: i),
                ),
            ],
          );
        },
      ),
    ),
  );

  void _history(BuildContext context, List<(String, String, String)> h) =>
      openPage(
        context,
        Scaffold(
          appBar: AppBar(title: const Text('Work history')),
          body: h.isEmpty
              ? const Empty(
                  'Nothing recorded for this part yet. Jobs and notes that '
                  'name it show up here.',
                )
              : ListView(
                  children: [
                    for (final (d, kind, title) in h)
                      ListTile(
                        leading: Icon(
                          kind == 'Job'
                              ? Icons.build_outlined
                              : kind == 'Change'
                              ? Icons.change_history
                              : Icons.sticky_note_2_outlined,
                        ),
                        title: Text(title),
                        subtitle: Text(
                          [if (d.isNotEmpty) fmtD(d), kind].join(' · '),
                        ),
                      ),
                  ],
                ),
        ),
      );

  Future<void> _catalog(BuildContext context, BuildItem b) async {
    final r = b.catRef.trim();
    if (r.startsWith('http')) {
      await launchUrl(Uri.parse(r), mode: LaunchMode.externalApplication);
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Catalog reference'),
        content: Text(
          r.isEmpty
              ? 'No catalogue reference yet. Add one with Edit (e.g. the '
                    'PET page and item number, or a link).'
              : r,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

/// Asks which unit (engine, gearbox, axle) of [car] line [b] sits on, and
/// puts it there. Units that sit on [b] are not offered.
Future<void> pickUnitFor(
  BuildContext context,
  Store st,
  Car car,
  BuildItem b,
) async {
  final lines = st.buildOf(car.id);
  final below = {for (final x in allLinesOn(b.id, lines)) x.id};
  final units = [
    for (final u in lines)
      if (u.id != b.id &&
          u.id != b.on &&
          !below.contains(u.id) &&
          isUnitLine(u, lines))
        u,
  ];
  final others = [
    for (final u in lines)
      if (u.isPart &&
          u.id != b.id &&
          u.id != b.on &&
          !below.contains(u.id) &&
          !units.contains(u))
        u,
  ]..sort((x, y) => x.name.compareTo(y.name));
  final pick = await showModalBottomSheet<BuildItem>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(c).size.height * .8,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: Text(
                b.isFact
                    ? 'Which part is ${b.name} about?'
                    : 'Which unit is ${b.name} fitted on?',
                style: PL.heading(18),
              ),
              subtitle: b.isFact
                  ? null
                  : const Text(
                      'It comes off the car with that unit and goes back '
                      'on with it.',
                    ),
            ),
            for (final u in units)
              ListTile(
                leading: Icon(systemIcons[unitSystem(u)] ?? Icons.settings),
                title: Text(u.name),
                subtitle: Text([unitSystem(u), u.status].join(' · ')),
                onTap: () => Navigator.pop(c, u),
              ),
            if (others.isNotEmpty)
              ExpansionTile(
                title: const Text('Another part'),
                children: [
                  for (final u in others)
                    ListTile(
                      dense: true,
                      title: Text(u.name),
                      subtitle: Text(u.system),
                      onTap: () => Navigator.pop(c, u),
                    ),
                ],
              ),
          ],
        ),
      ),
    ),
  );
  if (pick != null) st.setBuildOn(car.id, b, pick.id);
}

/// Asks before merging [gone] into [keep] (one part recorded on two
/// lines), then merges. Returns true when merged.
Future<bool> confirmMergeBuild(
  BuildContext context,
  Store st,
  Car car,
  BuildItem keep,
  BuildItem gone,
) async {
  if (!await confirm(
    context,
    'Merge ${gone.name} into ${keep.name}?',
    'Use this when both lines are the same part. ${keep.name} stays and '
        'takes ${gone.name}\'s number${gone.number.isEmpty ? '' : ' (${gone.number})'}, '
        'notes, photos and the parts sitting on it. Then ${gone.name} is '
        'deleted. This cannot be undone.',
    ok: 'Merge',
  )) {
    return false;
  }
  await st.mergeBuild(car.id, keep, gone);
  return true;
}

/// Asks which other line of [car] is the same part as [b], and merges
/// that line into [b].
Future<void> pickMergeInto(
  BuildContext context,
  Store st,
  Car car,
  BuildItem b,
) async {
  final lines = st.buildOf(car.id);
  final others =
      [
        for (final x in lines)
          if (x.id != b.id && x.isFact == b.isFact && x.on != b.id) x,
      ]..sort((x, y) {
        // Lines that look like the same unit first, then by name.
        final sx = isUnitLine(b, lines) && sameUnit(b, x) ? 0 : 1;
        final sy = isUnitLine(b, lines) && sameUnit(b, y) ? 0 : 1;
        return sx != sy ? sx - sy : x.name.compareTo(y.name);
      });
  final pick = await showModalBottomSheet<BuildItem>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(c).size.height * .8,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: Text(
                'Which line is the same part as ${b.name}?',
                style: PL.heading(18),
              ),
              subtitle: Text('It is merged into ${b.name} and deleted.'),
            ),
            for (final x in others)
              ListTile(
                dense: true,
                title: Text(x.name),
                subtitle: Text(
                  [
                    x.system,
                    x.number,
                    if (!x.isFact) x.status,
                  ].where((t) => t.isNotEmpty).join(' · '),
                ),
                onTap: () => Navigator.pop(c, x),
              ),
          ],
        ),
      ),
    ),
  );
  if (pick != null && context.mounted) {
    await confirmMergeBuild(context, st, car, b, pick);
  }
}

/// Adds a photo to part line [b]: a new one from the camera or the phone,
/// or one already in the app (the photo inbox), as the editor offers
/// (owner 2026-12-15).
Future<void> addPartPhoto(
  BuildContext context,
  Store st,
  Car car,
  BuildItem b, {
  required String role,
}) async {
  final pick = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Take a photo'),
            onTap: () => Navigator.pop(c, 'camera'),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Choose from phone gallery'),
            onTap: () => Navigator.pop(c, 'gallery'),
          ),
          ListTile(
            key: const Key('from-inbox'),
            leading: const Icon(Icons.inbox_outlined),
            title: const Text('Choose from photos in the app'),
            subtitle: const Text('Photo inbox and car photos'),
            onTap: () => Navigator.pop(c, 'inbox'),
          ),
          const SizedBox(height: 12),
        ],
      ),
    ),
  );
  if (pick == null || !context.mounted) return;
  if (pick == 'inbox') {
    await openPage(
      context,
      PhotoInbox(car: car, tagFor: b.id, tagName: b.name),
    );
    return;
  }
  await addPhoto(
    context,
    st,
    car,
    items: [b.id],
    role: role,
    system: b.system,
    camera: pick == 'camera',
    many: pick == 'gallery',
  );
}
