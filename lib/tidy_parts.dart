// How a car's parts list is put together (owner 2026-12-15). Three things
// went wrong on the Mustang II's list:
// - facts were stored as parts ("Previous exterior colour", "Engine
//   identification", "Engine markings"): a fact cannot be fitted or taken
//   off, so it is its own kind of line (BuildItem.kind 'fact'), shown
//   under Car facts or on the line it describes (the V6's numbers on the
//   V6), never counted as a part;
// - the V6's own pieces (timing cover, intake manifold) sat on the car on
//   their own: a line can now sit on another line (BuildItem.on), and it
//   comes off the car with it;
// - "Drivetrain" meant the engine and the gearbox, next to a separate
//   Engine: split into Engine, Transmission and Driveline (systems.dart).
// Claude cannot see the owner's records, so nothing here changes them on
// its own: [tidyProposals] lists what looks wrong, and the owner ticks
// what to move in the app (screens/tidy_parts_page.dart).
import 'models.dart';
import 'systems.dart';

/// Words that make a line a fact about the car, not a part.
final _factWords = RegExp(
  r'identification|\bident\b|markings?|stamp(ed|ing)?s?\b|serial|'
  r'\bvin\b|chassis number|engine number|build date|casting date|'
  r'date code|data plate|id plate|id tag|colou?r (code|history)|'
  r'(previous|original|former|old|factory) (exterior |interior )?colou?r|'
  r'^colou?r\b|paint code|trim code|production|kimlik|şasi no|motor no',
  caseSensitive: false,
);

/// Whether [b] reads like a fact (a number or a colour), not a part.
bool looksLikeFact(BuildItem b) => !b.isFact && _factWords.hasMatch(b.name);

/// Words of a line that is a whole unit other parts are fitted on.
final _unitWords = RegExp(
  r'engine(?! ?(bay|compartment|cover|lid))|motor|\bv ?[68]\b|\bsbf\b|'
  r'\b\d{3,4} ?(cc|ci)\b|gearbox|'
  r'transmission|toploader|şanzıman|rear axle|axle assembly|'
  r'differential|diferansiyel',
  caseSensitive: false,
);

/// Words of a piece, never a whole unit ("Engine mounts", "Engine
/// identification").
final _pieceWords = RegExp(
  r'mount|cover|gasket|seal|\boil\b|bracket|hose|belt|filter|pulley|'
  r'sensor|bolt|identification|marking|number|stamp|bay|wiring|harness|'
  r'shield|cable|switch|gauge|light|lamp|starter|wiper|window|blower|'
  r'heater|\bfan\b|seat|relay|solenoid|pump',
  caseSensitive: false,
);

/// Parts that sit on the body, not on the engine, whatever their name
/// says (a Ford starter relay is on the inner fender, owner 2026-12-15).
final _offUnit = RegExp(
  r'relay|solenoid|fuse|regulator|\bswitch|horn|battery|wiring|harness',
  caseSensitive: false,
);

/// Whether [b] is a whole unit (an engine, gearbox, axle) that other
/// lines can sit on: it already has lines on it, or its name says so.
bool isUnitLine(BuildItem b, Iterable<BuildItem> all) =>
    b.isPart &&
    (all.any((x) => x.on == b.id) ||
        // "Clutch assembly" is a piece of the gearbox side, not a unit:
        // the name must say engine, gearbox or axle (owner 2026-12-15).
        (b.on.isEmpty &&
            _unitWords.hasMatch(b.name) &&
            !_pieceWords.hasMatch(b.name)));

/// What is bolted to each kind of unit, by the piece's own name.
final _boltOn = <String, RegExp>{
  'Engine': RegExp(
    r'timing|intake|manifold|carb|distributor|water pump|oil pump|oil pan|'
    r'\bsump\b|valve cover|rocker|cylinder head|\bheads?\b|alternator|'
    r'starter motor|^starter$|fuel pump|thermostat|pulley|harmonic|balancer|'
    r'crank|'
    r'cam ?shaft|piston|header|oil filter|dipstick|\bblock\b|spark plug|'
    r'plug lead|plug wire|ignition coil|air cleaner|\bpcv\b|\begr\b|choke|'
    r'throttle body|fan\b|flywheel|flexplate|engine mount|'
    r'emme manifold|egzoz manifold|triger|karbüratör|distribütör|su pompası',
    caseSensitive: false,
  ),
  'Transmission': RegExp(
    r'shift|gear ?stick|gear lever|clutch|bellhousing|throwout|'
    r'release bearing|tail ?shaft housing|speedo(meter)? gear|'
    r'transmission mount|gearbox mount|vites|debriyaj',
    caseSensitive: false,
  ),
  'Driveline': RegExp(
    r'differential|\bdiff\b|axle shaft|half ?shaft|pinion|ring gear|'
    r'axle bearing|diff cover|limited slip|\blsd\b',
    caseSensitive: false,
  ),
};

/// The system a unit line belongs to, by its name first (a "V6 Engine
/// assembly" filed under Drivetrain is still an engine).
String unitSystem(BuildItem u) {
  final s = unitByName(u);
  return s.isEmpty ? u.system : s;
}

/// What [u]'s name says it is: 'Engine', 'Transmission' or 'Driveline',
/// or '' when the name names no such unit. Only these can be one unit
/// recorded twice: a "Fuel system" filed under Engine with parts on it is
/// not an engine (owner 2026-12-17).
String unitByName(BuildItem u) {
  final n = u.name.toLowerCase();
  if (RegExp(r'gearbox|transmission|toploader|şanzıman').hasMatch(n)) {
    return 'Transmission';
  }
  if (RegExp(r'axle|differential|diferansiyel').hasMatch(n)) {
    return 'Driveline';
  }
  // "Engine bay" is a body area, not an engine (owner 2026-12-17).
  if (RegExp(
    r'engine(?! ?(bay|compartment|cover|lid))|motor|\bv ?[68]\b|\bsbf\b|'
    r'\d (cc|ci)\b|\b(289|302|351)\b|cologne|windsor',
  ).hasMatch(n)) {
    return 'Engine';
  }
  return '';
}

/// The unit [b] is most likely a piece of, among [units] in the same
/// state (fitted pieces go on the fitted engine), or null.
BuildItem? unitFor(BuildItem b, List<BuildItem> units) {
  final same = [
    for (final u in units)
      if (u.id != b.id && u.place == b.place) u,
  ];
  if (same.isEmpty) return null;
  // Same detail ("Engine: 2.8 V6") is the strongest sign.
  if (b.unit.isNotEmpty) {
    final byUnit = [
      for (final u in same)
        if (u.unit == b.unit) u,
    ];
    if (byUnit.length == 1 && _fits(b, byUnit.single)) return byUnit.single;
  }
  final fits = [
    for (final u in same)
      if (_fits(b, u)) u,
  ];
  return fits.length == 1 ? fits.single : null;
}

bool _fits(BuildItem b, BuildItem u) =>
    !_offUnit.hasMatch(b.name) &&
    (_boltOn[unitSystem(u)]?.hasMatch(b.name) ?? false);

/// What one proposed move does to one line.
enum TidyKind { fact, onUnit, refile }

/// One proposed change, for the owner to tick or leave.
class TidyProposal {
  final TidyKind kind;
  final BuildItem line;

  /// For [TidyKind.fact] and [TidyKind.onUnit]: the unit it goes on, or
  /// null (a fact about the whole car).
  final BuildItem? unit;

  /// For [TidyKind.refile]: the proposed system.
  final String system;
  const TidyProposal(this.kind, this.line, {this.unit, this.system = ''});

  /// "Fact on V6 Engine assembly", "On V6 Engine assembly", "Transmission".
  String get label => switch (kind) {
    TidyKind.fact =>
      unit == null ? 'Becomes a car fact' : 'Becomes a fact on ${unit!.name}',
    TidyKind.onUnit => 'Goes on ${unit!.name}',
    TidyKind.refile => 'Was Drivetrain, goes under $system',
  };

  /// The fields to write for it ([system] may be changed by the owner).
  Map<String, dynamic> changes({String? system}) => switch (kind) {
    TidyKind.fact => {
      'kind': 'fact',
      'on': unit?.id ?? '',
      if (unit != null && line.oldSystem) 'system': unitSystem(unit!),
    },
    TidyKind.onUnit => {
      'on': unit!.id,
      if (line.oldSystem) 'system': system ?? line.system,
    },
    TidyKind.refile => {'system': system ?? this.system},
  };
}

/// Everything on [lines] (one car's build sheet) that looks out of place:
/// facts stored as parts, pieces of a unit stored on the car on their own,
/// and lines still filed under the old "Drivetrain". One proposal per
/// line, in that order.
List<TidyProposal> tidyProposals(List<BuildItem> lines) {
  final units = [
    for (final b in lines)
      if (isUnitLine(b, lines) && !looksLikeFact(b)) b,
  ];
  final engines = [
    for (final u in units)
      if (unitSystem(u) == 'Engine' && u.place == 'Fitted') u,
  ];
  final out = <TidyProposal>[];
  final done = <String>{};
  for (final b in lines) {
    if (!looksLikeFact(b)) continue;
    // "Engine identification" goes on the engine when there is one.
    final onEngine =
        RegExp(r'engine|motor', caseSensitive: false).hasMatch(b.name) &&
        engines.length == 1;
    out.add(
      TidyProposal(
        TidyKind.fact,
        b,
        unit: b.on.isNotEmpty
            ? lines.where((x) => x.id == b.on).firstOrNull
            : onEngine
            ? engines.single
            : null,
      ),
    );
    done.add(b.id);
  }
  for (final b in lines) {
    if (done.contains(b.id) || !b.isPart || b.on.isNotEmpty) continue;
    if (units.any((u) => u.id == b.id)) continue;
    final u = unitFor(b, units);
    if (u == null) continue;
    out.add(
      TidyProposal(
        TidyKind.onUnit,
        b,
        unit: u,
        system: b.oldSystem ? unitSystem(u) : '',
      ),
    );
    done.add(b.id);
  }
  for (final b in lines) {
    if (done.contains(b.id) || !b.oldSystem) continue;
    out.add(
      TidyProposal(
        TidyKind.refile,
        b,
        system: units.any((u) => u.id == b.id) ? unitSystem(b) : b.system,
      ),
    );
  }
  return out;
}

/// The lines sitting directly on [unitId].
List<BuildItem> linesOn(String unitId, Iterable<BuildItem> all) => [
  for (final b in all)
    if (b.on == unitId && b.id != unitId) b,
];

/// Every line on [unitId], also lines on those, each right after the line
/// it sits on. Safe against a loop in the data.
List<BuildItem> allLinesOn(String unitId, Iterable<BuildItem> all) => [
  for (final (b, _) in treeLinesOn(unitId, all)) b,
];

/// Every line on [unitId] as a tree, each right under the line it sits on
/// (owner 2026-12-16: ball joints on the lower control arms showed under
/// the coil springs). Depth 1 is straight on the unit. Safe against loops.
List<(BuildItem, int)> treeLinesOn(String unitId, Iterable<BuildItem> all) {
  final out = <(BuildItem, int)>[];
  final seen = {unitId};
  void walk(String id, int depth) {
    for (final c in linesOn(id, all)) {
      if (!seen.add(c.id)) continue;
      out.add((c, depth));
      walk(c.id, depth + 1);
    }
  }

  walk(unitId, 1);
  return out;
}

/// The fields a part on a unit takes when the unit is saved as [data]:
/// where the unit is, it is too (the timing cover comes off with the V6).
/// Facts on it only follow nothing: they describe it wherever it is.
Map<String, dynamic>? carriedWith(BuildItem piece, Map<String, dynamic> data) {
  if (piece.isFact || piece.isGroup) return null;
  final place = '${data['place'] ?? ''}';
  final fate = '${data['fate'] ?? ''}';
  if (place.isEmpty || (piece.place == place && piece.fate == fate)) {
    return null;
  }
  return {
    'place': place,
    'fate': fate,
    if (place == 'Off the car' && '${data['removedOn'] ?? ''}'.isNotEmpty)
      'removedOn': data['removedOn'],
    if (place == 'Fitted' && '${data['fittedOn'] ?? ''}'.isNotEmpty)
      'fittedOn': data['fittedOn'],
  };
}

/// Possible double counts on one car's lines: the same part twice in one
/// system, and one physical part listed on two lines.
class DoubleCount {
  final String what; // "Timing cover" or a physical part's id
  final List<BuildItem> lines;
  final bool samePhysical;

  /// One engine (gearbox, axle) on two lines: offered as a merge.
  final bool sameUnit;
  const DoubleCount(
    this.what,
    this.lines, {
    this.samePhysical = false,
    this.sameUnit = false,
  });
}

/// The name of a unit without the words that only say how much of it
/// there is: "V8 Engine assembly" and "V8 Engine block" are both "v8".
String _unitCore(String name) => _key(name)
    .replaceAll(
      RegExp(
        r'\b(engine|motor|assembly|assy|complete|komple|block|blok|'
        r'long|short|bare|unit)\b',
      ),
      ' ',
    )
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Letters and digits of a number, '?' and spaces dropped.
String _alnum(String s) => s.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

/// Whether two unit lines are likely one engine (gearbox, axle): same
/// kind, same place, and the same number as far as both are readable
/// (E0AE D3 ?? and E0AE-D3C), or the same core name.
bool sameUnit(BuildItem a, BuildItem b) {
  if (unitSystem(a) != unitSystem(b) || a.place != b.place) return false;
  // A car has one engine and one gearbox: two fitted are one recorded
  // twice ("Gearbox assembly" and "Transmission casing", owner
  // 2026-12-15). Not the driveline: an axle and its differential are two.
  if (a.place == 'Fitted' &&
      unitByName(a) == unitByName(b) &&
      (unitByName(a) == 'Engine' || unitByName(a) == 'Transmission')) {
    return true;
  }
  final na = _alnum(a.number), nb = _alnum(b.number);
  if (na.length >= 4 && nb.length >= 4) {
    final n = na.length < nb.length ? na.length : nb.length;
    return na.substring(0, n) == nb.substring(0, n);
  }
  final ca = _unitCore(a.name), cb = _unitCore(b.name);
  return ca.isNotEmpty && ca == cb;
}

/// The line kept when [lines] (one unit recorded twice) are merged: the
/// one with things on it, then the "assembly", then the fullest record.
BuildItem keepOf(List<BuildItem> lines, Iterable<BuildItem> all) {
  int score(BuildItem b) =>
      linesOn(b.id, all).length * 100 +
      (RegExp(r'assembly|assy', caseSensitive: false).hasMatch(b.name)
          ? 50
          : 0) +
      b.items.length * 10 +
      [
        b.number,
        b.brand,
        b.note,
        b.catRef,
        b.fittedOn,
      ].where((x) => x.isNotEmpty).length;
  return ([...lines]..sort((x, y) => score(y).compareTo(score(x)))).first;
}

/// The fields [keep] takes when [gone] is merged into it: its own values
/// stay, empty ones are filled from [gone], two different numbers are
/// both kept, notes are joined, physical parts are pooled.
Map<String, dynamic> mergedLine(BuildItem keep, BuildItem gone) {
  String fill(String k, String g) => k.isNotEmpty ? k : g;
  final ka = _alnum(keep.number), ga = _alnum(gone.number);
  final number = gone.number.isEmpty || ka == ga
      ? keep.number
      : keep.number.isEmpty
      ? gone.number
      : '${keep.number} / ${gone.number}';
  return {
    'number': number,
    'brand': fill(keep.brand, gone.brand),
    'position': fill(keep.position, gone.position),
    'fittedOn': fill(keep.fittedOn, gone.fittedOn),
    'removedOn': fill(keep.removedOn, gone.removedOn),
    'catRef': fill(keep.catRef, gone.catRef),
    'photoRefs': [
      keep.photoRefs,
      gone.photoRefs,
    ].where((x) => x.isNotEmpty).join(' '),
    'note': [
      keep.note,
      if (gone.note.isNotEmpty && gone.note != keep.note)
        '${gone.name}: ${gone.note}',
    ].where((x) => x.isNotEmpty).join('\n'),
    'items': {...keep.items, ...gone.items}.toList(),
    if (keep.confidence == 'Unknown' && gone.confidence != 'Unknown')
      'confidence': gone.confidence,
  };
}

String _key(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'\s*#\d+$'), '')
    .replaceAll(RegExp(r'[^a-z0-9ğüşöçı]+'), ' ')
    .trim();

List<DoubleCount> doubleCounts(List<BuildItem> lines) {
  final out = <DoubleCount>[];
  final byName = <String, List<BuildItem>>{};
  for (final b in lines) {
    if (!b.isPart) continue;
    // Left and right, or front and rear, are two parts, not one twice.
    // The number is left out: one relay may be recorded once by its Ford
    // number and once by a maker's (owner 2026-12-15: 7311 and
    // B6AZ-11450-A). Two in the same place are flagged, never changed.
    // A part on another engine or gearbox is another part (owner
    // 2026-12-15: an oil filter on the V6 and one on the V8).
    final k =
        '${b.system}|${_key(b.name)}|${_key(b.position)}|${b.where}|${b.on}';
    byName.putIfAbsent(k, () => []).add(b);
  }
  for (final g in byName.values) {
    // Spares kept on the shelf may come in twos (owner 2026-12-15: two
    // starter relays, both "Keep as spare").
    final allSpare = g.every(
      (b) => b.place != 'Fitted' && b.fate == 'Keep as spare',
    );
    if (g.length > 1 && !allSpare && !g.any((b) => isUnitLine(b, lines))) {
      out.add(DoubleCount(g.first.name, g));
    }
  }
  // One engine recorded twice ("V8 Engine assembly" E0AE D3 ?? and "V8
  // Engine block" E0AE-D3C, owner 2026-12-15): two units of the same
  // kind, in the same place, whose names or numbers match.
  final units = [
    for (final b in lines)
      if (isUnitLine(b, lines)) b,
  ];
  final paired = <String>{};
  for (final a in units) {
    if (paired.contains(a.id)) continue;
    final same = [
      a,
      for (final b in units)
        if (b.id != a.id && !paired.contains(b.id) && sameUnit(a, b)) b,
    ];
    if (same.length > 1) {
      paired.addAll(same.map((b) => b.id));
      out.add(DoubleCount(a.name, same, sameUnit: true));
    }
  }
  final byItem = <String, List<BuildItem>>{};
  for (final b in lines) {
    for (final i in b.items) {
      byItem.putIfAbsent(i, () => []).add(b);
    }
  }
  for (final e in byItem.entries) {
    if (e.value.length > 1) {
      out.add(DoubleCount(e.key, e.value, samePhysical: true));
    }
  }
  return out;
}

/// The systems in map order, each with its unit lines (and what sits on
/// them) and its loose parts. Facts are left out (they are shown on
/// their unit or under Car facts).
class SystemGroup {
  final String system;
  final List<BuildItem> units;
  final List<BuildItem> loose;
  const SystemGroup(this.system, this.units, this.loose);
  int count(Iterable<BuildItem> all) =>
      units.length +
      loose.length +
      [for (final u in units) ...allLinesOn(u.id, all)]
          .where((b) => b.isPart)
          .length;
}

/// Lines filed in a sub-level ([inFolders], lib/sub_levels.dart) are left
/// out: the map shows them in their folder.
List<SystemGroup> groupForMap(
  List<BuildItem> lines, {
  Set<String> inFolders = const {},
}) {
  final ids = {for (final b in lines) b.id};
  final top = [
    for (final b in lines)
      if (b.isPart &&
          !inFolders.contains(b.on) &&
          (b.on.isEmpty || !ids.contains(b.on)))
        b,
  ];
  return [
    for (final s in systems)
      if (top.where((b) => b.system == s).toList() case final l
          when l.isNotEmpty)
        SystemGroup(
          s,
          [
            for (final b in l)
              if (isUnitLine(b, lines)) b,
          ],
          [
            for (final b in l)
              if (!isUnitLine(b, lines)) b,
          ],
        ),
  ];
}

/// The car's facts that sit on no line (colour history, VIN notes).
List<BuildItem> carFacts(List<BuildItem> lines) {
  final ids = {for (final b in lines) b.id};
  return [
    for (final b in lines)
      if (b.isFact && (b.on.isEmpty || !ids.contains(b.on))) b,
  ];
}

/// A physical part whose state does not match its line: marked Fitted on
/// a line that is off the car, or Removed on a line kept as a spare
/// (owner 2026-12-17: LED headlights, taillights, grille brackets fitted
/// before "Link a spare" existed).
class StateMismatch {
  final Item item;
  final BuildItem line;
  const StateMismatch(this.item, this.line);

  /// Marked Removed (not Fitted): "It's on the car" does not apply.
  bool get removed => item.state == 'Removed';

  String get label => removed
      ? 'marked Removed, line is a spare'
      : 'marked fitted, line is off the car';
}

/// Every [StateMismatch] on [lines]. Parts fitted on an engine or gearbox
/// (Item.on) are fitted there, and are left out.
List<StateMismatch> stateMismatches(
  List<BuildItem> lines,
  Iterable<Item> items,
) {
  final byId = {for (final i in items) i.id: i};
  final out = <StateMismatch>[];
  for (final b in lines) {
    if (!b.isPart || b.place == 'Fitted') continue;
    final ids = {
      ...b.items,
      for (final i in items)
        if (i.slot == b.id) i.id,
    };
    for (final id in ids) {
      final i = byId[id];
      if (i == null || i.on.isNotEmpty) continue;
      final keep = const ['', 'Waiting to be fitted', 'Keep as spare'];
      if (i.fitted || (i.state == 'Removed' && keep.contains(b.fate))) {
        out.add(StateMismatch(i, b));
      }
    }
  }
  return out;
}
