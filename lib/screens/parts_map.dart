// The parts map (owner 2026-12-15): the car, and under each of its eight
// groups what is filed there. Engines, gearboxes and axles show the parts
// that sit on them, facts are kept apart, and lines that look wrong or
// counted twice are flagged, so the list can be checked at a glance.
import 'package:material_ui/material_ui.dart';

import '../bay_picture.dart';
import '../models.dart';
import '../store.dart';
import '../sub_levels.dart';
import '../systems.dart';
import '../theme.dart';
import '../tidy_parts.dart';
import '../widgets.dart';
import 'build_sheet.dart' show BuildItemPage;
import 'part_record.dart';
import 'sub_levels_page.dart';
import 'tidy_parts_page.dart';

/// Where each group sits on the side view (car facing left), as a
/// fraction of the picture's width and height.
const systemSpots = <String, (double, double)>{
  'Engine': (.20, .50),
  'Electrical': (.07, .28),
  'Transmission': (.38, .66),
  'Driveline': (.70, .70),
  'Chassis': (.20, .88),
  'Interior': (.50, .34),
  'Body & exterior': (.84, .40),
  'General': (.95, .12),
};

/// Whether the car's engine sits behind the rear axle (owner 2026-12-17:
/// the 911's engine is at the back, not under the bonnet).
bool rearEngined(Car c) {
  final s = '${c.make} ${c.model} ${c.name} ${c.generation}'.toLowerCase();
  if (s.contains('porsche')) {
    return RegExp(r'\b(356|911|912|930|964|993|996|997|991|992)').hasMatch(s);
  }
  if (s.contains('beetle') || s.contains('käfer') || s.contains('kafer')) {
    return true;
  }
  return false;
}

/// The spots for this car: on a rear-engined car the engine goes over the
/// engine lid at the back and Body & exterior takes the front spot. The
/// battery (Electrical) stays at the front, where the 911 keeps it.
Map<String, (double, double)> systemSpotsFor(Car c) {
  if (!rearEngined(c)) return systemSpots;
  return {
    ...systemSpots,
    'Engine': systemSpots['Body & exterior']!,
    'Body & exterior': systemSpots['Engine']!,
  };
}

class PartsMapPage extends StatefulWidget {
  final Car car;
  const PartsMapPage({super.key, required this.car});
  @override
  State<PartsMapPage> createState() => _PartsMapPageState();
}

class _PartsMapPageState extends State<PartsMapPage> {
  String? open = 'Engine';

  /// Units (engine, gearbox) whose parts are shown; closed by default
  /// (owner 2026-12-15: group the V8's parts, open to view).
  final openUnits = <String>{};

  /// Sub-levels whose contents are shown; closed by default.
  final openFolders = <String>{};

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = widget.car;
    final lines = st.buildOf(car.id);
    final folders = st.subLevelsOf(car.id);
    final folderIds = {for (final g in folders) g.id};
    final groups = {
      for (final g in groupForMap(lines, inFolders: folderIds)) g.system: g,
    };
    final toFold = folderSuggestionCount(st, car);
    final facts = carFacts(lines);
    final offFit = stateMismatches(lines, st.items);
    final checks =
        tidyProposals(lines).length +
        doubleCounts(lines).length +
        offFit.length;
    final mismatched = {for (final m in offFit) m.line.id};
    final doubled = {
      for (final d in doubleCounts(lines))
        for (final b in d.lines) b.id,
    };
    int count(String s) =>
        (groups[s]?.count(lines) ?? 0) +
        [
          for (final f in topFolders(s, folders))
            ...partsInFolder(f.id, lines, folders),
        ].length;
    final spots = systemSpotsFor(car);
    return Scaffold(
      appBar: AppBar(
        title: Text('Parts map · ${car.title}'),
        actions: [
          IconButton(
            key: const Key('sub-levels-page'),
            tooltip: 'Turn lines into sub-levels',
            icon: const Icon(Icons.create_new_folder_outlined),
            onPressed: () => openPage(context, SubLevelsPage(car: car)),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 40),
            children: [
              AspectRatio(
                aspectRatio: 2.3,
                child: LayoutBuilder(
                  builder: (context, box) => Stack(
                    children: [
                      Positioned.fill(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
                          child: Opacity(opacity: .55, child: BayPicture(car)),
                        ),
                      ),
                      for (final s in systems)
                        if (spots[s] case (final x, final y))
                          Positioned(
                            left: (box.maxWidth * x - 22).clamp(
                              0,
                              box.maxWidth - 44,
                            ),
                            top: (box.maxHeight * y - 22).clamp(
                              0,
                              box.maxHeight - 44,
                            ),
                            child: _Spot(
                              system: s,
                              count: count(s),
                              selected: open == s,
                              onTap: () =>
                                  setState(() => open = open == s ? null : s),
                            ),
                          ),
                    ],
                  ),
                ),
              ),
              if (checks > 0)
                Card(
                  margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                  child: ListTile(
                    leading: const Icon(Icons.rule, color: PL.orange),
                    title: Text(
                      '$checks line${checks == 1 ? '' : 's'} to check',
                    ),
                    subtitle: const Text(
                      'Facts stored as parts, pieces not on their unit, old '
                      'Drivetrain lines, possible double counts',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => openPage(context, TidyPartsPage(car: car)),
                  ),
                ),
              if (toFold > 0)
                Card(
                  margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                  child: ListTile(
                    key: const Key('folders-to-check'),
                    leading: const Icon(
                      Icons.create_new_folder_outlined,
                      color: PL.yellow,
                    ),
                    title: Text(
                      '$toFold line${toFold == 1 ? '' : 's'} look like '
                      'folders',
                    ),
                    subtitle: const Text(
                      'Blank parts used as sub-levels. Tick which become '
                      'sub-levels (no status, not counted as a part)',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => openPage(context, SubLevelsPage(car: car)),
                  ),
                ),
              for (final s in systems)
                _SystemCard(
                  folders: folders,
                  openFolders: openFolders,
                  onFolder: (id) => setState(
                    () => openFolders.contains(id)
                        ? openFolders.remove(id)
                        : openFolders.add(id),
                  ),
                  car: car,
                  system: s,
                  group: groups[s],
                  lines: lines,
                  doubled: doubled,
                  mismatched: mismatched,
                  count: count(s),
                  open: open == s,
                  onTap: () => setState(() => open = open == s ? null : s),
                  openUnits: openUnits,
                  onUnit: (id) => setState(
                    () => openUnits.contains(id)
                        ? openUnits.remove(id)
                        : openUnits.add(id),
                  ),
                ),
              Card(
                margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                clipBehavior: Clip.antiAlias,
                child: ExpansionTile(
                  shape: const Border(),
                  leading: const Icon(Icons.info_outline),
                  title: const Text('Car facts'),
                  subtitle: const Text('Numbers and colours. Not parts.'),
                  trailing: Text(
                    '${facts.length}',
                    style: const TextStyle(color: PL.muted),
                  ),
                  children: [
                    if (facts.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'No facts about the whole car yet. Facts about an '
                          'engine are on its page.',
                          style: TextStyle(color: PL.muted),
                        ),
                      ),
                    for (final b in facts) _line(context, car, b, 0, false),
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

/// A group's marker on the car picture.
class _Spot extends StatelessWidget {
  final String system;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  const _Spot({
    required this.system,
    required this.count,
    required this.selected,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) => Tooltip(
    message: '$system: $count',
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: SizedBox(
        width: 44,
        height: 44,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? PL.red : PL.surface2,
                border: Border.all(
                  color: count == 0 ? PL.border : PL.yellow,
                  width: 2,
                ),
              ),
              child: Icon(
                systemIcons[system],
                size: 20,
                color: count == 0 ? PL.muted : PL.text,
              ),
            ),
            Positioned(
              right: -2,
              top: -4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: count == 0 ? PL.surface2 : PL.yellow,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: count == 0 ? PL.muted : Colors.black,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _SystemCard extends StatelessWidget {
  final List<BuildItem> folders;
  final Set<String> openFolders;
  final ValueChanged<String> onFolder;
  final Car car;
  final String system;
  final SystemGroup? group;
  final List<BuildItem> lines;
  final Set<String> doubled;
  final Set<String> mismatched;
  final int count;
  final bool open;
  final VoidCallback onTap;
  final Set<String> openUnits;
  final ValueChanged<String> onUnit;
  const _SystemCard({
    required this.folders,
    required this.openFolders,
    required this.onFolder,
    required this.openUnits,
    required this.onUnit,
    required this.car,
    required this.system,
    required this.group,
    required this.lines,
    required this.doubled,
    required this.mismatched,
    required this.count,
    required this.open,
    required this.onTap,
  });

  /// An engine, gearbox or axle with, when opened, what sits on it.
  List<Widget> _unit(BuildContext context, BuildItem u, int depth) => [
    _line(
      context,
      car,
      u,
      depth,
      doubled.contains(u.id),
      offFit: mismatched.contains(u.id),
      unit: true,
      onIt: allLinesOn(u.id, lines).length,
      expanded: openUnits.contains(u.id),
      onToggle: () => onUnit(u.id),
    ),
    if (openUnits.contains(u.id)) ...[
      for (final (x, d) in treeLinesOn(u.id, lines))
        _line(
          context,
          car,
          x,
          depth + d,
          doubled.contains(x.id),
          offFit: mismatched.contains(x.id),
        ),
      Padding(
        padding: EdgeInsets.only(left: 52.0 + depth * 24),
        child: Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: ValueKey('add-on-${u.id}'),
            icon: const Icon(Icons.add, size: 18),
            label: Text('Add a part on ${u.name}'),
            onPressed: () => openPage(
              context,
              BuildItemPage(
                car: car,
                preset: {
                  'system': unitSystem(u),
                  'unit': u.unit,
                  'on': u.id,
                  'place': u.place,
                  'fate': u.fate,
                },
              ),
            ),
          ),
        ),
      ),
    ],
  ];

  /// A sub-level (owner 2026-12-18): a gold folder with no status, only
  /// what is in it; opened, its sub-levels, units and parts, indented.
  List<Widget> _folder(BuildContext context, BuildItem f, int depth) {
    final c = contentsOf(f.id, lines, folders);
    final parts = partsInFolder(f.id, lines, folders);
    final isOpen = openFolders.contains(f.id);
    return [
      Padding(
        padding: EdgeInsets.fromLTRB(8.0 + depth * 24, 2, 8, 2),
        child: Material(
          color: PL.surface2,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            key: ValueKey('folder-row-${f.id}'),
            dense: true,
            contentPadding: const EdgeInsets.only(left: 10, right: 0),
            onTap: () => onFolder(f.id),
            leading: Icon(
              isOpen ? Icons.folder_open_outlined : Icons.folder_outlined,
              color: PL.yellow,
            ),
            title: Text(
              f.name,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: Color(0xFFF1E3A8),
              ),
            ),
            subtitle: Text(
              folderSummary(parts),
              style: const TextStyle(color: PL.muted),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(isOpen ? Icons.expand_less : Icons.expand_more),
                IconButton(
                  key: ValueKey('folder-menu-${f.id}'),
                  tooltip: 'Sub-level menu',
                  icon: const Icon(Icons.more_vert),
                  onPressed: () => subLevelMenu(context, car, f),
                ),
              ],
            ),
          ),
        ),
      ),
      if (isOpen) ...[
        for (final x in c.folders) ..._folder(context, x, depth + 1),
        for (final u in c.units) ..._unit(context, u, depth + 1),
        for (final b in c.loose)
          _line(
            context,
            car,
            b,
            depth + 1,
            doubled.contains(b.id),
            offFit: mismatched.contains(b.id),
            inFolder: true,
          ),
        if (c.folders.isEmpty && c.units.isEmpty && c.loose.isEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(56.0 + depth * 24, 4, 16, 8),
            child: TextButton.icon(
              key: ValueKey('add-in-${f.id}'),
              icon: const Icon(Icons.add, size: 18),
              label: Text('Empty. Add a part to ${f.name}'),
              onPressed: () => openPage(
                context,
                BuildItemPage(
                  car: car,
                  preset: {'system': f.system, 'on': f.id},
                ),
              ),
            ),
          ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final g = group;
    final top = topFolders(system, folders);
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: open ? PL.red : Colors.transparent),
      ),
      child: Column(
        children: [
          ListTile(
            onTap: onTap,
            leading: Icon(
              systemIcons[system],
              color: count == 0 ? PL.muted : PL.yellow,
            ),
            title: Text(
              system,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: count == 0 ? PL.muted : PL.text,
              ),
            ),
            subtitle: Text(systemHints[system] ?? ''),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('$count', style: const TextStyle(color: PL.muted)),
                Icon(open ? Icons.expand_less : Icons.expand_more),
              ],
            ),
          ),
          if (open && g == null && top.isEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Text(
                'Nothing filed here yet.',
                style: TextStyle(color: PL.muted),
              ),
            ),
          if (open) ...[
            for (final f in top) ..._folder(context, f, 0),
            if (g != null) ...[
              for (final u in g.units) ..._unit(context, u, 0),
              if ((g.units.isNotEmpty || top.isNotEmpty) && g.loose.isNotEmpty)
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'On the car itself',
                      style: TextStyle(color: PL.muted, fontSize: 13),
                    ),
                  ),
                ),
              for (final b in g.loose)
                _line(
                  context,
                  car,
                  b,
                  0,
                  doubled.contains(b.id),
                  offFit: mismatched.contains(b.id),
                ),
            ],
          ],
          // Lines marked "Not fitted" (the car does not have it) are not
          // parts on the map, but must be reachable to fix or delete
          // (owner 2026-12-17).
          if (open)
            if (lines
                    .where((b) => b.isAbsent && !b.isFact && b.system == system)
                    .toList()
                case final absent when absent.isNotEmpty)
              ExpansionTile(
                key: ValueKey('not-fitted-$system'),
                leading: const Icon(Icons.block, color: PL.muted),
                title: Text('Not fitted (${absent.length})'),
                subtitle: const Text('Lines saying this car does not have it'),
                children: [
                  for (final b in absent)
                    ListTile(
                      contentPadding: const EdgeInsets.only(left: 56, right: 8),
                      title: Text(b.name),
                      subtitle: b.note.isEmpty ? null : Text(b.note),
                      trailing: IconButton(
                        tooltip: 'Edit or delete',
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        onPressed: () =>
                            openPage(context, BuildItemPage(car: car, item: b)),
                      ),
                      onTap: () =>
                          openPage(context, BuildItemPage(car: car, item: b)),
                    ),
                ],
              ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextButton.icon(
                      key: ValueKey('add-to-$system'),
                      icon: const Icon(Icons.add, size: 18),
                      label: Text('Add a part to $system'),
                      onPressed: () => openPage(
                        context,
                        BuildItemPage(car: car, preset: {'system': system}),
                      ),
                    ),
                    TextButton.icon(
                      key: ValueKey('add-folder-to-$system'),
                      icon: const Icon(
                        Icons.create_new_folder_outlined,
                        size: 18,
                      ),
                      label: Text('Add a sub-level to $system'),
                      onPressed: () => addSubLevelFlow(context, car, system),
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

/// One line of the map: a unit, a piece on it (indented), or a fact.
Widget _line(
  BuildContext context,
  Car car,
  BuildItem b,
  int depth,
  bool doubled, {
  bool offFit = false,
  bool unit = false,
  int onIt = 0,
  bool expanded = false,
  VoidCallback? onToggle,
  bool inFolder = false,
}) {
  final st = StoreScope.of(context);
  final physical = b.items.where((id) => st.item(id) != null).length;
  // A piece "Fitted" on an engine that is off the car is fitted to the
  // engine, not to the car (owner 2026-12-15: V8 oil filter).
  final host = b.on.isEmpty
      ? null
      : st.buildOf(car.id).where((x) => x.id == b.on).firstOrNull;
  final where = host != null && b.place == 'Fitted' && host.place != 'Fitted'
      ? 'Fitted on ${host.name}'
      : b.status;
  return ListTile(
    dense: true,
    contentPadding: EdgeInsets.only(left: 16.0 + depth * 24, right: 12),
    leading: Icon(
      b.isFact
          ? Icons.info_outline
          : unit
          ? systemIcons[unitSystem(b)] ?? Icons.settings
          : depth > 0 && !inFolder
          ? Icons.subdirectory_arrow_right
          : systemIcons[b.system] ?? Icons.build_outlined,
      size: unit ? 22 : 18,
      color: b.isFact ? PL.yellow : (unit ? PL.text : PL.muted),
    ),
    title: Text(
      b.name,
      style: TextStyle(
        fontWeight: unit ? FontWeight.w700 : FontWeight.w400,
        color: b.isFact ? PL.yellow : null,
      ),
    ),
    subtitle: Text(
      [
        if (b.number.isNotEmpty) b.number,
        if (b.isFact) 'fact' else where,
        if (physical > 0) '$physical physical part${physical == 1 ? '' : 's'}',
        if (onIt > 0) '$onIt on it',
        if (doubled) 'counted twice?',
        if (offFit) 'part marked fitted, line is off the car',
      ].join(' · '),
      style: TextStyle(color: doubled || offFit ? PL.orange : PL.muted),
    ),
    onTap: () => openPage(context, PartRecordPage(car: car, itemId: b.id)),
    // Edit straight from the map (owner 2026-12-15: "Where is the pencil").
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (onToggle != null)
          IconButton(
            key: ValueKey('open-${b.id}'),
            tooltip: expanded ? 'Hide its parts' : 'Show its parts',
            icon: Icon(expanded ? Icons.expand_less : Icons.expand_more),
            onPressed: onToggle,
          ),
        IconButton(
          key: ValueKey('edit-${b.id}'),
          tooltip: 'Edit',
          icon: const Icon(Icons.edit_outlined, size: 20),
          onPressed: () => openPage(context, BuildItemPage(car: car, item: b)),
        ),
      ],
    ),
  );
}
