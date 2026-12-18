// Sub-levels of the parts map (owner 2026-12-18, see lib/sub_levels.dart):
// add, rename, move and delete them like the main groups, file a part in
// one, and turn the lines already used as folders into sub-levels once,
// by ticking them.
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../net_photo.dart';
import '../store.dart';
import '../sub_levels.dart';
import '../systems.dart';
import '../theme.dart';
import '../tidy_car.dart' show dismissedOf;
import '../widgets.dart';
import 'build_sheet.dart' show BuildItemPage, PhotoPage;
import 'car_photos.dart' show PhotoOrderButton;

/// Asks for a sub-level's name and note. Returns (name, note), or null.
Future<(String, String)?> subLevelDialog(
  BuildContext context, {
  required String title,
  required String where,
  String name = '',
  String note = '',
  String ok = 'Add',
}) async {
  final n = TextEditingController(text: name);
  final t = TextEditingController(text: note);
  final r = await showDialog<(String, String)>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('sub-level-name'),
              controller: n,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: 8),
            Text('Inside: $where', style: const TextStyle(color: PL.muted)),
            const SizedBox(height: 12),
            const Text(
              'A sub-level is only a folder on the parts map. It has no '
              'status, part number or cost. Put the real parts in it.',
              style: TextStyle(color: PL.muted, fontSize: 13),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: t,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Note (optional)'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('sub-level-ok'),
          onPressed: () {
            if (n.text.trim().isEmpty) return;
            Navigator.pop(d, (n.text.trim(), t.text.trim()));
          },
          child: Text(ok),
        ),
      ],
    ),
  );
  disposeAfterDialog([n, t]);
  return r;
}

/// Adds a sub-level under [system], inside [inside] ('' = straight under
/// the main group). Returns its id, or null.
Future<String?> addSubLevelFlow(
  BuildContext context,
  Car car,
  String system, {
  String inside = '',
}) async {
  final st = StoreScope.of(context);
  final groups = st.subLevelsOf(car.id);
  final parent = groups.where((g) => g.id == inside).firstOrNull;
  final r = await subLevelDialog(
    context,
    title: 'New sub-level',
    where: parent == null ? system : folderLabel(parent, groups),
  );
  if (r == null) return null;
  return st.addSubLevel(car.id, r.$1, system, inside: inside, note: r.$2);
}

/// Picks where a part sits on the map under main group [system]: ''
/// (straight under it) or a sub-level id. Null when cancelled. Offers
/// "New sub-level…" too.
Future<String?> pickFolder(
  BuildContext context,
  Car car,
  String system, {
  String current = '',
  Set<String> exclude = const {},
  String title = 'Where it sits on the map',
}) async {
  final st = StoreScope.of(context);
  final groups = st.subLevelsOf(car.id);
  final rows = <(BuildItem, int)>[];
  void walk(List<BuildItem> level, int depth) {
    for (final g in level) {
      if (exclude.contains(g.id)) continue;
      rows.add((g, depth));
      walk(foldersIn(g.id, groups), depth + 1);
    }
  }

  walk(topFolders(system, groups), 0);
  final r = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(c).size.height * .75,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(title, style: const TextStyle(fontSize: 18)),
            ),
            ListTile(
              key: const Key('folder-none'),
              selected: current.isEmpty,
              leading: Icon(systemIcons[system] ?? Icons.build_outlined),
              title: Text('$system (no sub-level)'),
              onTap: () => Navigator.pop(c, ''),
            ),
            for (final (g, depth) in rows)
              ListTile(
                key: ValueKey('folder-${g.id}'),
                selected: current == g.id,
                contentPadding: EdgeInsets.only(left: 16.0 + 24 * depth),
                leading: const Icon(Icons.folder_outlined, color: PL.yellow),
                title: Text(g.name),
                onTap: () => Navigator.pop(c, g.id),
              ),
            ListTile(
              key: const Key('folder-new'),
              leading: const Icon(Icons.create_new_folder_outlined),
              title: const Text('New sub-level…'),
              onTap: () => Navigator.pop(c, '\u0000new'),
            ),
          ],
        ),
      ),
    ),
  );
  if (r == '\u0000new' && context.mounted) {
    return addSubLevelFlow(context, car, system);
  }
  return r;
}

/// The menu of sub-level [g] (owner 2026-12-18: create, edit and delete
/// sub-levels like the main groups).
Future<void> subLevelMenu(BuildContext context, Car car, BuildItem g) async {
  final st = StoreScope.of(context);
  final groups = st.subLevelsOf(car.id);
  final lines = st.buildOf(car.id);
  final parts = partsInFolder(g.id, lines, groups);
  final photos = st.photosOfItem(car.id, g.id);
  final v = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(g.name, style: const TextStyle(fontSize: 18)),
                  const SizedBox(height: 2),
                  Text(
                    'Sub-level in '
                    '${[g.system, for (final x in folderPath(g, groups)..removeLast()) x.name].join(' › ')}'
                    ' · ${folderSummary(parts)}',
                    style: const TextStyle(color: PL.muted, fontSize: 13),
                  ),
                  if (g.note.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(g.note, style: const TextStyle(fontSize: 13)),
                  ],
                ],
              ),
            ),
            for (final (key, icon, label) in [
              ('rename', Icons.edit_outlined, 'Rename or add a note'),
              ('add-part', Icons.add, 'Add a part here'),
              (
                'add-folder',
                Icons.create_new_folder_outlined,
                'Add a sub-level inside',
              ),
              (
                'move',
                Icons.drive_file_move_outlined,
                'Move to another place…',
              ),
              if (photos.isNotEmpty)
                (
                  'photos',
                  Icons.photo_library_outlined,
                  'Photos (${photos.length})',
                ),
              ('part', Icons.description_outlined, 'Turn into a real part'),
            ])
              ListTile(
                key: ValueKey('menu-$key'),
                leading: Icon(icon),
                title: Text(label),
                onTap: () => Navigator.pop(c, key),
              ),
            ListTile(
              key: const ValueKey('menu-delete'),
              leading: const Icon(Icons.delete_outline, color: PL.red),
              title: const Text(
                'Delete sub-level',
                style: TextStyle(color: PL.red),
              ),
              onTap: () => Navigator.pop(c, 'delete'),
            ),
          ],
        ),
      ),
    ),
  );
  if (v == null || !context.mounted) return;
  switch (v) {
    case 'rename':
      final r = await subLevelDialog(
        context,
        title: 'Sub-level',
        where: [
          g.system,
          for (final x in folderPath(g, groups)..removeLast()) x.name,
        ].join(' › '),
        name: g.name,
        note: g.note,
        ok: 'Save',
      );
      if (r != null) st.editSubLevel(car.id, g, r.$1, r.$2);
    case 'add-part':
      await openPage(
        context,
        BuildItemPage(car: car, preset: {'system': g.system, 'on': g.id}),
      );
    case 'add-folder':
      await addSubLevelFlow(context, car, g.system, inside: g.id);
    case 'move':
      await _move(context, car, g);
    case 'photos':
      await openPage(context, _FolderPhotos(car: car, folderId: g.id));
    case 'part':
      if (await confirm(
        context,
        'Make ${g.name} a real part?',
        'It gets back the status and details it had before it was a '
            'sub-level, and counts as a part again. What is in it stays in it.',
        ok: 'Make it a part',
      )) {
        await st.setSubLevel(car.id, [g], group: false);
      }
    case 'delete':
      final inside = [
        for (final b in st.buildAllOf(car.id))
          if (b.on == g.id) b,
      ];
      final up = groups.where((x) => x.id == g.on).firstOrNull;
      final upName = up?.name ?? g.system;
      if (await confirm(
        context,
        'Delete "${g.name}"?',
        inside.isEmpty
            ? 'It is empty. No part is deleted.'
            : 'What is in it moves up into $upName. No part is deleted, and '
                  'their status, photos and costs stay as they are.\n\n'
                  '${inside.map((b) => b.name).take(12).join('\n')}'
                  '${inside.length > 12 ? '\n…' : ''}',
        ok: 'Delete sub-level',
      )) {
        await st.deleteSubLevel(car.id, g);
      }
  }
}

Future<void> _move(BuildContext context, Car car, BuildItem g) async {
  final st = StoreScope.of(context);
  final groups = st.subLevelsOf(car.id);
  final sys = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Move ${g.name} to which group?',
                style: const TextStyle(fontSize: 18),
              ),
            ),
            for (final s in systems)
              ListTile(
                key: ValueKey('move-sys-$s'),
                selected: s == g.system,
                leading: Icon(systemIcons[s]),
                title: Text(s),
                onTap: () => Navigator.pop(c, s),
              ),
          ],
        ),
      ),
    ),
  );
  if (sys == null || !context.mounted) return;
  final own = folderTree(g.id, groups);
  final to = await pickFolder(
    context,
    car,
    sys,
    current: g.system == sys ? g.on : '',
    exclude: own,
    title: 'Inside which sub-level?',
  );
  if (to == null) return;
  st.moveSubLevel(car.id, g, sys, to);
}

/// The photos tagged to a sub-level (e.g. the engine bay's).
class _FolderPhotos extends StatelessWidget {
  final Car car;
  final String folderId;
  const _FolderPhotos({required this.car, required this.folderId});
  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final g = st.subLevelsOf(car.id).where((x) => x.id == folderId).firstOrNull;
    final ph = st.byDate(st.photosOfItem(car.id, folderId));
    return Scaffold(
      appBar: AppBar(
        title: Text(g?.name ?? 'Photos'),
        actions: const [PhotoOrderButton()],
      ),
      body: GridView.count(
        crossAxisCount: 3,
        padding: const EdgeInsets.all(4),
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
        children: [
          for (final p in ph)
            InkWell(
              onTap: () => openPage(context, PhotoPage(car: car, photo: p)),
              child: NetPhoto(
                imageUrl: p.thumb.isEmpty ? p.url : p.thumb,
                fit: BoxFit.cover,
              ),
            ),
        ],
      ),
    );
  }
}

/// The lines that look like folders, for the owner to turn into
/// sub-levels once (owner 2026-12-18: "his choice, not automatic").
int folderSuggestionCount(Store st, Car car) => folderSuggestions(
  st.buildOf(car.id),
  st.items,
  kept: dismissedOf(car),
).where((s) => s.likely).length;

class SubLevelsPage extends StatefulWidget {
  final Car car;
  const SubLevelsPage({super.key, required this.car});
  @override
  State<SubLevelsPage> createState() => _SubLevelsPageState();
}

class _SubLevelsPageState extends State<SubLevelsPage> {
  final flipped = <String>{};
  bool busy = false;

  bool ticked(FolderSuggestion s) => flipped.contains(s.line.id) != s.likely;

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = widget.car;
    final lines = st.buildOf(car.id);
    final photos = <String, int>{};
    for (final p in st.photosOf(car.id)) {
      for (final id in p.items) {
        photos[id] = (photos[id] ?? 0) + 1;
      }
    }
    final all = folderSuggestions(
      lines,
      st.items,
      photos: photos,
      kept: dismissedOf(st.car(car.id) ?? car),
    );
    final likely = all.where((s) => s.likely).toList();
    final other = all.where((s) => !s.likely).toList();
    final on = all.where(ticked).toList();
    Widget row(FolderSuggestion s) {
      final where = [
        s.line.system,
        if (lines.where((x) => x.id == s.line.on).firstOrNull case final u?)
          'on ${u.name}',
      ].join(' · ');
      return CheckboxListTile(
        key: ValueKey('fold-${s.line.id}'),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: ticked(s),
        onChanged: busy
            ? null
            : (_) => setState(() {
                if (!flipped.remove(s.line.id)) flipped.add(s.line.id);
              }),
        title: Text.rich(
          TextSpan(
            text: s.line.name,
            children: [
              TextSpan(
                text: '  $where',
                style: const TextStyle(color: PL.muted, fontSize: 13),
              ),
            ],
          ),
        ),
        subtitle: Text(
          [s.why, s.line.status].join(' · '),
          style: const TextStyle(fontSize: 12.5),
        ),
      );
    }

    Widget head(String t) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 4),
      child: Text(
        t.toUpperCase(),
        style: const TextStyle(
          color: PL.yellow,
          fontWeight: FontWeight.w700,
          fontSize: 13,
          letterSpacing: .3,
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: Text('Sub-levels · ${car.title}')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              const Text(
                'These lines hold other parts (or are waiting for some) and '
                'may be folders. Ticked ones become sub-levels: they lose '
                'their status and stop counting as a part. Name, note, photos '
                'and the parts inside stay. Nothing changes until you press '
                'the button.',
                style: TextStyle(color: PL.muted, fontSize: 13),
              ),
              if (all.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'No part line holds other parts.',
                    style: TextStyle(color: PL.muted),
                  ),
                ),
              if (likely.isNotEmpty) ...[
                head(
                  'Look like folders · ${likely.where(ticked).length} ticked',
                ),
                for (final s in likely) row(s),
              ],
              if (other.isNotEmpty) ...[
                head('Hold parts but look like real parts · left unticked'),
                for (final s in other) row(s),
              ],
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('make-sub-levels'),
                onPressed: busy || on.isEmpty
                    ? null
                    : () async {
                        setState(() => busy = true);
                        await st.setSubLevel(car.id, [
                          for (final s in on) s.line,
                        ], group: true);
                        // Suggested but left unticked: a real part. Not
                        // suggested again (it stays on this page, unticked).
                        for (final s in likely) {
                          if (!ticked(s)) {
                            await st.dismissTidy(car.id, keptKey(s.line));
                          }
                        }
                        if (!context.mounted) return;
                        setState(() {
                          busy = false;
                          flipped.clear();
                        });
                        snack(
                          context,
                          '${on.length} sub-level${on.length == 1 ? '' : 's'} '
                          'made',
                        );
                      },
                icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                label: Text(
                  'Turn ${on.length} ticked into sub-level'
                  '${on.length == 1 ? '' : 's'}',
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'You can change any one later: a sub-level\'s menu has '
                  '"Turn into a real part".',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: PL.muted, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
