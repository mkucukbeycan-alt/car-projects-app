// Tidy up one car (owner 2026-12-18, after the knowledge-export review:
// "1,2,3,5"). Four kinds of suggestion, all found from records already
// stored, none of them applied on its own:
//
// 1. Car facts for AI: fact lines of the build sheet that are not yet in
//    the car's own facts card, so every AI text starts with them, whatever
//    system the chat is about.
// 2. Spare doubles: a build-sheet line off the car with no physical part
//    on it, and a part in stock on no line, that look like the same thing.
// 3. Parts for planned work: part numbers typed in a planned item's
//    "Parts" text that match a part in stock, so readiness can count it.
//    A number that differs from a stock part only in its last digits is
//    shown as a warning: one of the two is probably wrong.
// 5. Wishlist: items with nearly the same title that are not already in
//    one package, and items ticked Done with no Work done record.
//
// Nothing here writes. The page (lib/screens/tidy_car_page.dart) shows
// the suggestions; the owner ticks what to apply. "Not the same" answers
// are kept on the car (field [tidyDismissedField]) so they are not
// suggested again.
import 'models.dart';

/// Car field holding the suggestions the owner answered "not the same".
const tidyDismissedField = 'tidyDismissed';

/// The dismissed suggestion keys of [car].
Set<String> dismissedOf(Car car) => {
  for (final x in (car.data[tidyDismissedField] as List?) ?? const [])
    if ('$x'.isNotEmpty) '$x',
};

const _stop = {
  'the',
  'and',
  'for',
  'with',
  'from',
  'pair',
  'set',
  'kit',
  'new',
  'used',
  'mustang',
  'ford',
  'porsche',
  'car',
  'part',
  'parts',
  'spare',
  'replacement',
  'install',
  'installation',
  'complete',
  'genuine',
  'original',
  'oem',
};

/// Words of a name, cut to their first five letters so "joint" and
/// "joints", "replace" and "replacement" meet.
Set<String> stems(String s) => {
  for (final m in RegExp(r'[a-z0-9çğıöşü]{3,}').allMatches(s.toLowerCase()))
    if (!_stop.contains(m[0])) m[0]!.length > 5 ? m[0]!.substring(0, 5) : m[0]!,
};

/// A part number with only its letters and digits, lower case.
String normNo(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

final _left = RegExp(r'\b(left|lh|driver|sol)\b');
final _right = RegExp(r'\b(right|rh|passenger|sağ)\b');

/// 'L', 'R' or '' from the words of a name.
String sideOf(String s) {
  final t = s.toLowerCase();
  final l = _left.hasMatch(t), r = _right.hasMatch(t);
  return l == r ? '' : (l ? 'L' : 'R');
}

/// A name without its piece number ("Door clip #3" -> "Door clip").
String baseName(String s) => s.replaceFirst(RegExp(r'\s*#\d+$'), '').trim();

/// Part-number-like words of a text: letters and digits mixed or long
/// digit runs, at least 4 characters once cleaned (3 if it mixes letters
/// and digits, like "F17").
List<String> partNumbersIn(String text) {
  final out = <String>[];
  for (final m in RegExp(r'[A-Za-z0-9][A-Za-z0-9.\-/]*').allMatches(text)) {
    final n = normNo(m[0]!);
    final digit = n.contains(RegExp(r'[0-9]'));
    final letter = n.contains(RegExp(r'[a-z]'));
    if (!digit) continue;
    if (n.length >= 4 || (n.length == 3 && letter)) {
      if (!out.contains(n)) out.add(n);
    }
  }
  return out;
}

/// True when [no] (cleaned) is the number of [i] or is in its name as a
/// word of its own.
bool _hasNumber(Item i, String no) {
  if (no.isEmpty) return false;
  if (normNo(i.partNo) == no) return true;
  return partNumbersIn('${i.partNo} ${i.name}').contains(no);
}

/// True when two cleaned numbers differ only in their last one or two
/// characters (99710703800 / 99710703801).
bool nearNumber(String a, String b) {
  if (a == b || a.length != b.length || a.length < 6) return false;
  final cut = a.length - 2;
  return a.substring(0, cut) == b.substring(0, cut);
}

// ---------------- 1. car facts for AI ----------------

/// One fact line offered for the car's facts card.
class FactLine {
  final BuildItem line;
  final String text;
  const FactLine(this.line, this.text);
  String get key => 'fact:${line.id}';
}

/// The line written into the facts card for fact [b].
String factText(BuildItem b) {
  final rest = [
    b.number,
    b.note,
  ].where((x) => x.trim().isNotEmpty).map((x) => x.trim()).join(' · ');
  return rest.isEmpty ? b.name.trim() : '${b.name.trim()}: $rest';
}

/// Fact lines of [lines] about the whole car, not yet in [car]'s facts
/// card. Facts about one engine, gearbox or axle are [unitFactSuggestions].
List<FactLine> factSuggestions(Car car, List<BuildItem> lines) {
  final have = normNo(car.aiFacts);
  final dismissed = dismissedOf(car);
  final units = unitLines(lines);
  return [
    for (final b in lines)
      if (b.isFact && unitChoices(b, units).isEmpty)
        if (FactLine(b, factText(b)) case final f
            when !dismissed.contains(f.key) &&
                (have.isEmpty || !have.contains(normNo(f.text))))
          f,
  ];
}

/// The facts card with [add] appended, one line each.
String withFacts(String aiFacts, Iterable<String> add) => [
  if (aiFacts.trim().isNotEmpty) aiFacts.trim(),
  for (final a in add) '- $a',
].join('\n');

// Owner 2026-12-18 ("Split car facts from unit facts"): a fact about one
// engine, gearbox or axle ("Crankshaft balance: 2MA" is the V8's) does not
// go on the car's facts card, where an AI reads it as true for the whole
// car. It moves into the note of that unit, and the AI text tells a unit's
// note with the unit.

final _unitWords = RegExp(
  r'engine|gearbox|transmission|toploader|\bc4\b|axle|differential',
);
final _unitName = RegExp(
  r'^(gearbox|transmission|engine|differential)\b|engine assembly|'
  r'\baxle assembly|rear axle|front axle|differential$',
);
final _notUnit = RegExp(
  r'mount|shifter|starter|servo|flexplate|bellhousing|casing|harness|'
  r'\bbay\b|motor|wiring|tag|cover|pump',
);
final _carWide = RegExp(
  r'identity|history|vehicle|registration|\bvin\b|drivetrain',
);

/// Engines, gearboxes and axles: by their name, or a line with parts on
/// it whose name says so.
List<BuildItem> unitLines(List<BuildItem> lines) {
  final hasParts = {
    for (final b in lines)
      if (b.on.isNotEmpty && !b.isFact) b.on,
  };
  return [
    for (final b in lines)
      if (b.isPart && !_notUnit.hasMatch(b.name.toLowerCase()))
        if (_unitName.hasMatch(b.name.toLowerCase()) ||
            (hasParts.contains(b.id) &&
                _unitWords.hasMatch(b.name.toLowerCase())))
          b,
  ];
}

/// The units fact [f] may belong to, best first; empty when it is about
/// the whole car. Engine, gearbox and axle facts only.
List<BuildItem> unitChoices(BuildItem f, List<BuildItem> units) {
  if (!f.isFact) return const [];
  final on = units.where((u) => u.id == f.on).firstOrNull;
  if (on != null) return [on, ...units.where((u) => u != on)];
  const kinds = {'Engine', 'Transmission', 'Driveline'};
  if (!kinds.contains(f.system)) return const [];
  if (_carWide.hasMatch(f.name.toLowerCase()) ||
      RegExp(r'identity|history|vehicle').hasMatch(f.unit.toLowerCase())) {
    return const [];
  }
  final same = [
    for (final u in units)
      if (u.system == f.system) u,
  ];
  if (same.isEmpty) return const [];
  int score(BuildItem u) => u.unit.isNotEmpty && u.unit == f.unit ? 0 : 1;
  return [...same]..sort((a, b) => score(a).compareTo(score(b)));
}

/// A fact about one unit, with the unit it most likely belongs to.
class UnitFact {
  final BuildItem fact;
  final List<BuildItem> choices; // never empty
  /// The unit it belongs to, when the records say so (it sits on it, or
  /// it is the only unit with the same detail); null = the owner picks.
  final BuildItem? sure;
  const UnitFact(this.fact, this.choices, this.sure);
  String get key => 'unitfact:${fact.id}';
  String get text => factText(fact);
}

/// Facts of [lines] that belong to one engine, gearbox or axle.
List<UnitFact> unitFactSuggestions(Car car, List<BuildItem> lines) {
  final dismissed = dismissedOf(car);
  final units = unitLines(lines);
  final out = <UnitFact>[];
  for (final f in lines) {
    final cs = unitChoices(f, units);
    if (cs.isEmpty) continue;
    final u = UnitFact(f, cs, null);
    if (dismissed.contains(u.key)) continue;
    final onIt = cs.first.id == f.on;
    final same = [
      for (final c in cs)
        if (c.unit.isNotEmpty && c.unit == f.unit) c,
    ];
    // The fact repeats a unit's own number ("Gearbox donor: RAN-BM").
    final no = normNo(f.number);
    final byNo = [
      for (final c in cs)
        if (no.isNotEmpty && normNo(c.number) == no) c,
    ];
    out.add(
      UnitFact(
        f,
        cs,
        onIt
            ? cs.first
            : byNo.length == 1
            ? byNo.first
            : (same.length == 1 ? same.first : null),
      ),
    );
  }
  return out;
}

/// The unit's note with [facts] added, one line each, skipping a line it
/// already holds.
String noteWithFacts(String note, Iterable<BuildItem> facts) {
  final have = normNo(note);
  return [
    if (note.trim().isNotEmpty) note.trim(),
    for (final f in facts)
      if (have.isEmpty || !have.contains(normNo(factText(f)))) factText(f),
  ].join('\n');
}

// ---------------- 2. spare doubles ----------------

/// A build line off the car with no part on it, and the stock part (all
/// its pieces) that looks like the same thing.
class SparePair {
  final BuildItem line;
  final List<Item> items; // pieces of one name, never empty
  final bool sameNumber;
  const SparePair(this.line, this.items, this.sameNumber);
  String get key => 'spare:${line.id}:${items.first.id}';
}

/// Parts of [car] in stock: on the car's list or in the workshop bought
/// for it.
bool _stockOf(Item i, String car) =>
    i.state == 'In stock' &&
    (i.carId == car || (i.carId.isEmpty && i.costCar == car));

/// Off-car lines without a part, paired with the stock part on no line
/// that looks like it. A pair with the same part number comes first.
List<SparePair> spareSuggestions(
  Car car,
  List<BuildItem> lines,
  List<Item> items,
) {
  final dismissed = dismissedOf(car);
  final onLine = {for (final b in lines) ...b.items};
  final stock = [
    for (final i in items)
      if (_stockOf(i, car.id) && i.slot.isEmpty && !onLine.contains(i.id)) i,
  ];
  final groups = <String, List<Item>>{};
  for (final i in stock) {
    (groups[baseName(i.name).toLowerCase()] ??= []).add(i);
  }
  final open = [
    for (final b in lines)
      if (b.isPart && b.place != 'Fitted' && b.items.isEmpty) b,
  ];
  final out = <SparePair>[];
  final used = <String>{};
  // Pairs with a part number first, then by how many words they share.
  final scored = <(int, SparePair)>[];
  for (final b in open) {
    final nos = partNumbersIn(b.number);
    final w = stems(b.name);
    final side = sideOf('${b.name} ${b.position}');
    for (final pieces in groups.values) {
      final i = pieces.first;
      final s = sideOf(i.name);
      if (side.isNotEmpty && s.isNotEmpty && side != s) continue;
      final same = nos.any((n) => _hasNumber(i, n));
      final shared = w.intersection(stems(i.name)).length;
      final ok = same || (shared >= 2 && shared * 2 >= w.length);
      if (!ok) continue;
      final p = SparePair(b, pieces, same);
      if (dismissed.contains(p.key)) continue;
      scored.add(((same ? 100 : 0) + shared, p));
    }
  }
  scored.sort((a, b) => b.$1.compareTo(a.$1));
  for (final (_, p) in scored) {
    final g = baseName(p.items.first.name).toLowerCase();
    if (used.contains('l:${p.line.id}') || used.contains('g:$g')) continue;
    used
      ..add('l:${p.line.id}')
      ..add('g:$g');
    out.add(p);
  }
  out.sort((a, b) => a.line.ord.compareTo(b.line.ord));
  return out;
}

// ---------------- 3. parts for planned work ----------------

/// A stock part whose number is typed in a planned item's parts text.
class NeedMatch {
  final WishItem wish;
  final String number; // as found in the text, cleaned
  final List<Item> items; // pieces of one name, never empty
  /// Set when the stock number only nearly matches: the stock part's
  /// number as stored, to show both.
  final String differs;
  const NeedMatch(this.wish, this.number, this.items, {this.differs = ''});
  bool get exact => differs.isEmpty;
  String get key => 'need:${wish.id}:${items.first.id}';
}

/// Stock parts matching the numbers typed in active planned items of
/// [car]. Parts already needed by any active item (on any car, [claims])
/// are left out.
List<NeedMatch> needSuggestions(
  Car car,
  List<WishItem> wishes,
  List<Item> items,
  Map<String, List<String>> claims,
) {
  final dismissed = dismissedOf(car);
  final stock = [
    for (final i in items)
      if (_stockOf(i, car.id) && (claims[i.id]?.isEmpty ?? true)) i,
  ];
  final out = <NeedMatch>[];
  for (final w in wishes) {
    if (!w.active || w.merged || w.project || w.parts.trim().isEmpty) {
      continue;
    }
    final have = {for (final n in w.needs) ...n.items};
    final seen = <String>{};
    for (final no in partNumbersIn(w.parts)) {
      final hit = <String, List<Item>>{};
      final near = <String, List<Item>>{};
      for (final i in stock) {
        if (have.contains(i.id)) continue;
        final g = baseName(i.name).toLowerCase();
        if (_hasNumber(i, no)) {
          (hit[g] ??= []).add(i);
        } else if (nearNumber(no, normNo(i.partNo)) ||
            partNumbersIn(i.name).any((n) => nearNumber(no, n))) {
          (near[g] ??= []).add(i);
        }
      }
      for (final MapEntry(:key, :value) in hit.entries) {
        if (!seen.add(key)) continue;
        final m = NeedMatch(w, no, value);
        if (!dismissed.contains(m.key)) out.add(m);
      }
      for (final MapEntry(:key, :value) in near.entries) {
        if (!seen.add(key)) continue;
        final i = value.first;
        final m = NeedMatch(
          w,
          no,
          value,
          differs: i.partNo.isNotEmpty ? i.partNo : i.name,
        );
        if (!dismissed.contains(m.key)) out.add(m);
      }
    }
  }
  return out;
}

/// The need written into [w] for [m]: one line, all pieces of the part.
/// [taken]: keys given to needs added in the same step.
Map<String, dynamic> needFor(
  WishItem w,
  NeedMatch m, [
  Set<String> taken = const {},
]) {
  final used = {for (final n in w.needs) n.k, ...taken};
  var k = 1;
  while (used.contains('n$k')) {
    k++;
  }
  final i = m.items.first;
  return PartNeed({
    'k': 'n$k',
    'name': baseName(i.name),
    'partNo': i.partNo.isNotEmpty ? i.partNo : m.number.toUpperCase(),
    'qty': m.items.length,
    'items': [for (final x in m.items) x.id],
  }).toMap();
}

// ---------------- 5. wishlist ----------------

/// Two active items with nearly the same title.
class WishDouble {
  final WishItem a, b;
  const WishDouble(this.a, this.b);
}

bool _related(WishItem x, WishItem y) =>
    x.parent == y.id ||
    y.parent == x.id ||
    (x.parent.isNotEmpty && x.parent == y.parent) ||
    x.distinct.contains(y.id) ||
    y.distinct.contains(x.id);

/// Share of title words two items have in common (0 to 1).
double titleOverlap(String a, String b) {
  final x = stems(a), y = stems(b);
  if (x.isEmpty || y.isEmpty) return 0;
  return x.intersection(y).length / x.union(y).length;
}

/// Active items of a car that read as the same work: at least 60% of
/// their title words shared, not already one package, not reviewed as
/// different work.
List<WishDouble> wishDoubles(List<WishItem> wishes) {
  final act = [
    for (final w in wishes)
      if (w.active && !w.merged) w,
  ];
  return [
    for (var i = 0; i < act.length; i++)
      for (var j = i + 1; j < act.length; j++)
        if (!_related(act[i], act[j]) &&
            titleOverlap(act[i].title, act[j].title) >= 0.6)
          WishDouble(act[i], act[j]),
  ];
}

/// Items ticked Done that have no Work done record yet.
List<WishItem> doneNotRecorded(Car car, List<WishItem> wishes) {
  final dismissed = dismissedOf(car);
  return [
    for (final w in wishes)
      if (w.status == 'Done' &&
          w.job.isEmpty &&
          !dismissed.contains('done:${w.id}'))
        w,
  ];
}

/// Everything the page would show, for the count on the car's Home.
int tidyCount({
  required Car car,
  required List<BuildItem> lines,
  required List<Item> items,
  required List<WishItem> wishes,
  required Map<String, List<String>> claims,
}) =>
    factSuggestions(car, lines).length +
    unitFactSuggestions(car, lines).length +
    spareSuggestions(car, lines, items).length +
    needSuggestions(car, wishes, items, claims).length +
    wishDoubles(wishes).length +
    doneNotRecorded(car, wishes).length;
