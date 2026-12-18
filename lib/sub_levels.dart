// Sub-levels of the parts map (owner 2026-12-18): "I am now actually
// using blank parts as sub-levels". Lines such as "Lighting", "Cooling
// system" or "Bumpers" held other parts but were stored as parts, so the
// map gave them a status ("Bought, waiting to fit") they cannot have, and
// counted them as parts.
//
// A sub-level is a build sheet line with kind 'group': a folder under one
// of the eight main groups (or inside another sub-level), with a name, a
// note and photos, but no status, number or cost. What is in it points at
// it with BuildItem.on, as a piece on an engine does; Store.buildOf leaves
// sub-levels out, so a part in a folder reads as a part on the car itself
// everywhere else (reports, checks, the AI brief).
//
// Real parts that hold other parts (the front header panel, a taillight
// housing off the car with its lenses on it, the V8) stay parts, with
// their status. Existing folder lines change only when the owner ticks
// them on the "Sub-levels" page ([folderSuggestions]).
import 'models.dart';
import 'tidy_parts.dart';

/// The sub-level [b] sits in directly, or null (on the car itself, or on
/// a real part).
BuildItem? folderOf(BuildItem b, Iterable<BuildItem> groups) {
  if (b.on.isEmpty) return null;
  for (final g in groups) {
    if (g.id == b.on) return g;
  }
  return null;
}

/// The sub-levels from the top down to [g] itself: Lighting, Taillights.
/// Safe against a loop in the data.
List<BuildItem> folderPath(BuildItem g, Iterable<BuildItem> groups) {
  final out = <BuildItem>[g];
  final seen = {g.id};
  var cur = folderOf(g, groups);
  while (cur != null && seen.add(cur.id)) {
    out.insert(0, cur);
    cur = folderOf(cur, groups);
  }
  return out;
}

/// "Electrical › Lighting › Taillights".
String folderLabel(BuildItem g, Iterable<BuildItem> groups) =>
    [g.system, for (final x in folderPath(g, groups)) x.name].join(' › ');

/// The sub-levels straight under main group [system] (in no other folder).
List<BuildItem> topFolders(String system, List<BuildItem> groups) => [
  for (final g in groups)
    if (g.system == system && folderOf(g, groups) == null) g,
];

/// The sub-levels straight inside [folderId].
List<BuildItem> foldersIn(String folderId, Iterable<BuildItem> groups) => [
  for (final g in groups)
    if (g.on == folderId && g.id != folderId) g,
];

/// [folderId] and every sub-level inside it, at any depth. Safe against
/// loops.
Set<String> folderTree(String folderId, Iterable<BuildItem> groups) {
  final out = {folderId};
  var grew = true;
  while (grew) {
    grew = false;
    for (final g in groups) {
      if (out.contains(g.on) && out.add(g.id)) grew = true;
    }
  }
  return out;
}

/// What is straight inside a sub-level (or a main group when [folderId]
/// is ''): its sub-levels, the units (engine, gearbox) and the loose
/// parts. [lines] are the car's lines without sub-levels.
class FolderContents {
  final List<BuildItem> folders;
  final List<BuildItem> units;
  final List<BuildItem> loose;
  const FolderContents(this.folders, this.units, this.loose);
}

FolderContents contentsOf(
  String folderId,
  List<BuildItem> lines,
  List<BuildItem> groups,
) {
  final here = [
    for (final b in lines)
      if (b.isPart && b.on == folderId) b,
  ];
  return FolderContents(
    foldersIn(folderId, groups),
    [
      for (final b in here)
        if (isUnitLine(b, lines)) b,
    ],
    [
      for (final b in here)
        if (!isUnitLine(b, lines)) b,
    ],
  );
}

/// Every part in [folderId], at any depth: in its sub-levels and on the
/// units in it too.
List<BuildItem> partsInFolder(
  String folderId,
  List<BuildItem> lines,
  List<BuildItem> groups,
) {
  final tree = folderTree(folderId, groups);
  final out = <BuildItem>[];
  for (final b in lines) {
    if (!b.isPart || !tree.contains(b.on)) continue;
    out.add(b);
    out.addAll(allLinesOn(b.id, lines).where((x) => x.isPart));
  }
  return out;
}

/// The short word of a status for a folder's summary.
const _short = {
  'On the car': 'on the car',
  'Bought, waiting to fit': 'waiting',
  'Spare (keep)': 'spare',
  'Taken off': 'taken off',
  'Ordered': 'ordered',
  'Planned': 'planned',
};

/// "11 parts · 2 on the car · 9 waiting", or "Empty".
String folderSummary(List<BuildItem> parts) {
  if (parts.isEmpty) return 'Empty';
  final n = <String, int>{};
  for (final b in parts) {
    final s = partStatusOf(b.place, b.fate);
    final w = _short[s] ?? 'other';
    n[w] = (n[w] ?? 0) + 1;
  }
  final head = '${parts.length} part${parts.length == 1 ? '' : 's'}';
  // One kind only: "4 parts · all waiting" reads better than repeating 4.
  if (n.length == 1) return '$head · all ${n.keys.single}';
  return [
    head,
    for (final w in _short.values.toSet())
      if (n[w] case final c?) '$c $w',
    if (n['other'] case final c?) '$c other',
  ].join(' · ');
}

/// Where a sub-level may move to without going inside itself: '' (straight
/// under its main group) or another sub-level outside its own tree.
List<BuildItem> moveTargets(BuildItem g, List<BuildItem> groups) {
  final own = folderTree(g.id, groups);
  return [
    for (final x in groups)
      if (!own.contains(x.id)) x,
  ];
}

// ---------------------------------------------------------------------------
// Turning existing folder lines into sub-levels, once, by the owner's ticks.

/// Words of a line that names an area or a set of parts, not one part.
final _folderWords = RegExp(
  r'\bsystems?\b|\band\b|&|\bseats\b|\bcarpets?\b|\btrims\b|\bpanels\b|'
  r'\blighting\b|\bwiring\b|\bsuspension\b|\bbay\b|\bcabin\b|\bbrakes\b|'
  r'\bglass\b|\bexhaust\b|\binterior\b|\bexterior\b|\belectrics\b',
  caseSensitive: false,
);

/// The key that remembers the owner kept [b] a part.
String keptKey(BuildItem b) => 'folder:${b.id}';

/// One line that may be a folder.
class FolderSuggestion {
  final BuildItem line;

  /// Ticked to start with: it reads like a folder, not like one part.
  final bool likely;

  /// Lines straight on it.
  final int inside;

  /// Why, in a few words, for the list.
  final String why;
  const FolderSuggestion(this.line, this.likely, this.inside, this.why);
}

/// Part lines that hold other parts (or name an area and hold none yet),
/// ticked when they read like a folder: no part number, no physical part
/// linked, not an engine, gearbox or axle, and a name such as "Cooling
/// system" or "Taillights" over "Taillight housings". The front header
/// panel, a taillight housing with a spare linked, the dashboard and the
/// engines are offered unticked: the owner decides.
///
/// Lines in [kept] (the owner left them parts once, key `folder:<id>`)
/// are offered unticked.
List<FolderSuggestion> folderSuggestions(
  List<BuildItem> lines,
  Iterable<Item> items, {
  Map<String, int> photos = const {},
  Set<String> kept = const {},
}) {
  final linked = {
    for (final i in items)
      if (i.slot.isNotEmpty) i.slot,
  };
  final out = <FolderSuggestion>[];
  for (final b in lines) {
    if (!b.isPart) continue;
    final on = linesOn(b.id, lines);
    final words = _folderWords.hasMatch(b.name);
    final plain =
        b.number.trim().isEmpty &&
        b.items.isEmpty &&
        !linked.contains(b.id) &&
        unitByName(b).isEmpty;
    if (on.isEmpty) {
      // "Seats", "Carpet", "Exhaust system": waiting for parts.
      if (plain && words && b.on.isEmpty && !kept.contains(keptKey(b))) {
        out.add(FolderSuggestion(b, true, 0, 'Empty for now'));
      }
      continue;
    }
    final stem = _stem(b.name);
    final namesKids =
        stem.length > 3 &&
        on.any((x) => x.name.toLowerCase().startsWith(stem)) &&
        b.name.trim().toLowerCase().endsWith('s');
    final likely = plain && (words || namesKids) && !kept.contains(keptKey(b));
    final n = photos[b.id] ?? 0;
    out.add(
      FolderSuggestion(
        b,
        likely,
        on.length,
        [
          '${on.length} inside',
          if (b.number.trim().isNotEmpty) 'has a part number',
          if (b.items.isNotEmpty || linked.contains(b.id)) 'spare linked',
          ?_unitWord[unitByName(b)],
          if (n > 0) '$n photo${n == 1 ? '' : 's'} stay with it',
        ].join(' · '),
      ),
    );
  }
  out.sort((a, b) {
    if (a.likely != b.likely) return a.likely ? -1 : 1;
    return 0;
  });
  return out;
}

const _unitWord = {
  'Engine': 'an engine',
  'Transmission': 'a gearbox',
  'Driveline': 'an axle',
};

/// "taillight" from "Taillights", "side marker" from "Side markers".
String _stem(String name) {
  final n = name.trim().toLowerCase();
  return n.endsWith('s') ? n.substring(0, n.length - 1) : n;
}
