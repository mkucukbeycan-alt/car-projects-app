// Assemblies (owner 2026-12-15): any part can have other parts fitted
// onto it. An engine in stock with its alternator, a gearbox with its
// clutch, an axle with its brakes. A part fitted onto an assembly:
// - has state Fitted, `on` = the assembly's id and the assembly's car;
// - is not a spare, and is on a car only while its assembly is;
// - moves with its assembly: fitting the assembly to a car (by hand or in
//   Work done) carries it along, with a 'carried' event in its history;
//   taking the assembly off carries it off too, unless the Work done says
//   otherwise for that part (kept, spare, sold, thrown away).
// Pure rules here; the writes are in lib/store.dart and the Work done
// transaction (lib/store_protect.dart).
import 'models.dart';
import 'part_history.dart';

/// States that end a part's time with you: its fitted parts go with it.
const goneStates = ['Sold', 'Scrapped', 'Lost'];

/// The parts fitted directly onto [assemblyId].
List<Item> partsOn(String assemblyId, Iterable<Item> items) => [
  for (final i in items)
    if (i.on == assemblyId && i.id != assemblyId) i,
];

/// Every part on [assemblyId], also parts on those parts (a pulley on the
/// alternator on the engine), each with the part it sits on, nearest
/// first. Safe against a loop in the data.
List<(Item part, String onId)> allPartsOn(
  String assemblyId,
  Iterable<Item> items,
) {
  final byOn = <String, List<Item>>{};
  for (final i in items) {
    if (i.on.isNotEmpty) byOn.putIfAbsent(i.on, () => []).add(i);
  }
  final out = <(Item, String)>[];
  final seen = {assemblyId};
  final queue = [assemblyId];
  while (queue.isNotEmpty) {
    final id = queue.removeAt(0);
    for (final c in byOn[id] ?? const <Item>[]) {
      if (!seen.add(c.id)) continue;
      out.add((c, id));
      queue.add(c.id);
    }
  }
  return out;
}

/// The assembly [i] is fitted onto, if it still exists.
Item? assemblyOf(Item i, Map<String, Item> byId) =>
    i.on.isEmpty ? null : byId[i.on];

/// Whether [i] is on a car now: fitted, and, when fitted onto an
/// assembly, that assembly is on the car too (the alternator on an
/// engine still in stock is not on the car).
bool onCarNow(Item i, Map<String, Item> byId) {
  final seen = <String>{};
  var x = i;
  while (true) {
    if (!x.fitted || !seen.add(x.id)) return false;
    if (x.on.isEmpty) return x.carId.isNotEmpty;
    final a = byId[x.on];
    if (a == null) return false;
    x = a;
  }
}

/// Why [part] cannot be fitted onto [assembly], or '' when it can.
String whyNotFitOn(Item part, Item assembly, Iterable<Item> items) {
  if (part.id == assembly.id) return 'a part cannot be fitted onto itself';
  if (allPartsOn(part.id, items).any((x) => x.$1.id == assembly.id)) {
    return '${assembly.name} is fitted on ${part.name}';
  }
  if (goneStates.contains(assembly.state)) {
    return '${assembly.name} is ${assembly.state.toLowerCase()}';
  }
  if (goneStates.contains(part.state)) {
    return '${part.name} is ${part.state.toLowerCase()}';
  }
  if (part.on == assembly.id) return 'it is already on ${assembly.name}';
  return '';
}

/// What a part on an assembly becomes when the assembly ends in [state]
/// on [car]: still fitted on it, or, when the assembly is sold, scrapped
/// or lost, the same as the assembly ("leaves with the engine").
PartState carriedState(String state, String car, String onId) =>
    goneStates.contains(state)
    ? PartState(state, car, '', onId)
    : PartState('Fitted', car, '', onId);

/// The history line of a part carried along with [assembly], e.g.
/// "Went on 74' Ford Mustang II with SBF 302 V8".
String carriedNote(
  String assembly,
  String state, {
  required String carName,
  required bool fittedToCar,
}) => switch (state) {
  'Sold' => 'Sold with $assembly',
  'Scrapped' => 'Thrown away with $assembly',
  'Lost' => 'Lost with $assembly',
  _ when fittedToCar =>
    'Went on ${carName.isEmpty ? 'a car' : carName} '
        'with $assembly',
  _ when carName.isEmpty => 'In the workshop with $assembly',
  _ => 'Off the car with $assembly',
};

/// The 'carried' event for [part] (sitting on [onId]) when the assembly
/// it belongs to ends in [state] on [car].
Map<String, dynamic> carriedEvent({
  required String id,
  required String date,
  required String state,
  required String car,
  required String onId,
  required String note,
  String job = '',
  String e = '',
}) {
  final s = carriedState(state, car, onId);
  return partEvent(
    id: id,
    act: 'carried',
    date: date,
    car: s.car,
    state: s.state,
    on: s.on,
    note: note,
    job: job,
    e: e,
  );
}

/// Whether [name] reads like something parts are fitted onto (an engine,
/// gearbox, axle…). Other parts (a windshield) do not offer "Fit a part
/// onto it" until something is on them (owner 2026-12-15: noise).
bool looksLikeAssembly(String name) => RegExp(
  r'engine|motor|\bv[68]\b|\bv ?8\b|\bsbf\b|\b\d{3,4} ?(cc|ci)\b|gearbox|'
  r'transmission|şanz|sanz|axle|aks|differential|diferansiyel|\bdiff\b|'
  r'transfer case|cylinder head|silindir kapa|block|blok',
  caseSensitive: false,
).hasMatch(name);
