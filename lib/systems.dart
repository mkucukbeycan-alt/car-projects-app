// The 8 main systems of a car. Parts, notes, jobs and photos all use this
// one short list, so things are easy to find; each has searchable
// subcomponents. A record has one main system and may also belong to others.
// The old free-text groups ("Doors", "Cooling", "Engine: 2.8 V6") and the
// older system names are mapped here.
//
// Owner 2026-12-15: "Drivetrain" covered both the engine and the gearbox
// while a separate Engine existed. It is split: Engine (the block and what
// is bolted to it), Transmission (gearbox, clutch, shifter) and Driveline
// (everything after the gearbox). A stored "Drivetrain" is read as one of
// the three from the record's own words ([systemName] with text); nothing
// is rewritten until the owner confirms it (lib/tidy_parts.dart).
import 'package:material_ui/material_ui.dart';

const systems = [
  'Engine',
  'Transmission',
  'Driveline',
  'Chassis',
  'Electrical',
  'Body & exterior',
  'Interior',
  'General',
];

const systemIcons = <String, IconData>{
  'Engine': Icons.settings_outlined,
  'Transmission': Icons.settings_input_component_outlined,
  'Driveline': Icons.linear_scale,
  'Chassis': Icons.tune,
  'Electrical': Icons.bolt_outlined,
  'Body & exterior': Icons.format_paint_outlined,
  'Interior': Icons.event_seat_outlined,
  'General': Icons.description_outlined,
};

/// Subcomponents of each system, shown as search hints and filters.
const subcomponents = <String, List<String>>{
  'Engine': [
    'Block & heads',
    'Fuel',
    'Ignition',
    'Cooling',
    'Oil',
    'Intake',
    'Exhaust',
    'Mounts',
    'Timing',
  ],
  'Transmission': ['Gearbox', 'Clutch', 'Shifter'],
  'Driveline': ['Driveshaft', 'Differential', 'Axles'],
  'Chassis': ['Suspension', 'Steering', 'Brakes', 'Wheels & tyres', 'Frame'],
  'Electrical': [
    'Battery & charging',
    'Starting',
    'Lighting',
    'Wiring',
    'Gauges',
    'Audio',
    'Locks & windows',
  ],
  'Body & exterior': [
    'Paint',
    'Panels',
    'Rust repair',
    'Glass',
    'Trim & chrome',
    'Seals',
    'Soft top',
  ],
  'Interior': ['Seats', 'Dashboard', 'Carpets', 'Headliner', 'Door cards'],
  'General': ['Documents', 'Inspection', 'Insurance', 'Purchase', 'History'],
};

/// What each system holds, in a line, for the parts map and pickers.
const systemHints = <String, String>{
  'Engine': 'The block and everything bolted to it',
  'Transmission': 'Gearbox, clutch and shifter',
  'Driveline': 'Driveshaft, rear axle and differential',
  'Chassis': 'Suspension, steering, brakes, wheels',
  'Electrical': 'Battery, lights, wiring, gauges',
  'Body & exterior': 'Paint, panels, glass, trim',
  'Interior': 'Seats, dashboard, carpets',
  'General': 'Papers and everything else',
};

/// The old system that was split in three (owner 2026-12-15).
const oldDrivetrain = 'Drivetrain';

/// The older system names, read as the current ones.
const _oldSystems = {
  'Body & paint': 'Body & exterior',
  'Suspension & steering': 'Chassis',
  'Brakes & wheels': 'Chassis',
  'Papers & general': 'General',
};

/// A stored system name as one of [systems], or '' if it is none. An old
/// "Drivetrain" is read from [text] (the record's name, detail or
/// subcomponent) as Engine, Transmission or Driveline.
String systemName(String s, [String text = '']) => systems.contains(s)
    ? s
    : s == oldDrivetrain
    ? fromDrivetrain(text)
    : (_oldSystems[s] ?? '');

final _transmission = RegExp(
  r'gearbox|transmission|\btrans\b|clutch|flywheel|bellhousing|throwout|'
  r'release bearing|shift|gear ?stick|gear lever|toploader|\bc4\b|'
  r'tiptronic|torque converter|şanzıman|debriyaj|vites',
);
final _driveline = RegExp(
  r'differential|\bdiff\b|axle|drive ?shaft|propshaft|prop shaft|\bcv\b|'
  r'u-?joint|universal joint|pinion|ring gear|transfer|half ?shaft|'
  r'diferansiyel|\baks\b|şaft',
);

/// Which of the three new systems an old "Drivetrain" record is, from its
/// own words. Engine words win only when no gearbox or axle words are
/// there; with no clue at all it is the gearbox side (Transmission).
String fromDrivetrain(String text) {
  final s = text.toLowerCase();
  if (_transmission.hasMatch(s)) return 'Transmission';
  if (_driveline.hasMatch(s)) return 'Driveline';
  final g = systemOf('', s);
  if (g == 'Engine') return 'Engine';
  return 'Transmission';
}

/// Stored extra systems, mapped to the current names, without [main].
/// An extra old "Drivetrain" on an engine record meant the gearbox side.
List<String> alsoSystems(Object? raw, String main, [String text = '']) => {
  for (final x in (raw is List ? raw : const []))
    if (_also('$x', text) case final n when n.isNotEmpty && n != main) n,
}.toList();

String _also(String s, String text) => s == oldDrivetrain
    ? switch (fromDrivetrain(text)) {
        'Engine' => 'Transmission',
        final n => n,
      }
    : systemName(s, text);

/// Whether a stored record still names the old "Drivetrain" (as its main
/// system or an extra one), so the owner can confirm where it goes.
bool namesDrivetrain(Map<String, dynamic> m) =>
    m['system'] == oldDrivetrain ||
    (m['also'] is List && (m['also'] as List).contains(oldDrivetrain));

// Checked in order: the first rule that matches wins.
final _rules = <(String, RegExp)>[
  (
    'Interior',
    RegExp(
      r'interior|seat|carpet|dash|console|headliner|door card|'
      r'steering wheel|upholster|glovebox|shift knob|gear knob|'
      r'döşeme|koltuk|torpido',
    ),
  ),
  (
    'Chassis',
    RegExp(
      r'brake|caliper|rotor|\bdiscs?\b|\bpads?\b|wheel|tyre|tire|\brims?\b|'
      r'spacer|\bhub|\blug|fren|jant|lastik|balata',
    ),
  ),
  (
    'Chassis',
    RegExp(
      r'suspens|steer|shock|strut|spring|damper|bush|control arm|wishbone|'
      r'sway|anti-roll|ball joint|tie rod|steering rack|alignment|geometr|'
      r'coilover|süspansiyon|direksiyon|amortisör',
    ),
  ),
  (
    'Transmission',
    RegExp(
      r'gearbox|transmission|\btrans\b|clutch|flywheel|toploader|\bc4\b|'
      r'tiptronic|bellhousing|throwout|shifter|gear ?stick|gear lever|'
      r'torque converter|şanzıman|debriyaj|vites',
    ),
  ),
  (
    'Driveline',
    RegExp(
      r'differential|\bdiff\b|axle|drive ?shaft|propshaft|prop shaft|\bcv\b|'
      r'u-?joint|universal joint|pinion|transfer|4wd|awd|rwd|half ?shaft|'
      r'diferansiyel',
    ),
  ),
  (
    'Electrical',
    RegExp(
      r'electr|battery|alternator|starter|wiring|harness|fuse|relay|lamp|'
      r'light|bulb|marker|indicator|ignition|coil|\bmsd\b|sensor|\becu\b|'
      r'\bdme\b|radio|audio|speaker|window motor|\block|switch|gauge|'
      r'akü|elektrik|sinyal',
    ),
  ),
  (
    'Engine',
    RegExp(
      r'engine|motor|block|\bheads?\b|cylinder|\bcam|crank|piston|valve|'
      r'intake|manifold|exhaust|header|carb|fuel|pump|injector|\boil\b|'
      r'filter|cool|radiator|thermostat|water|\baos\b|air.oil|\bims\b|'
      r'\brms\b|spark|plug|timing|belt|mount|gasket|\bv6\b|\bv8\b|\b302\b|'
      r'turbo|air ?box|throttle|\begr\b|\bpcv\b|yağ|soğutma|enjektör',
    ),
  ),
  (
    'Body & exterior',
    RegExp(
      r'body|paint|rust|panel|bumper|fender|\bwing|bonnet|hood|\bboot|trunk|'
      r'door|glass|windscreen|windshield|window|roof|soft ?top|seal|chrome|'
      r'badge|emblem|mirror|weld|sill|floor|kaporta|boya|trim',
    ),
  ),
  (
    'General',
    RegExp(
      r'paper|document|ruhsat|insur|sigorta|kasko|registration|\bvin\b|'
      r'inspection|muayene|\btax|vergi|plate|plaka|general|history|purchase',
    ),
  ),
];

/// Best guess of the system for a group or unit name, falling back to the
/// item's own name. Unknown things go to "General".
String systemOf(String group, [String name = '']) {
  for (final t in [group, name]) {
    final s = t.toLowerCase();
    if (s.isEmpty) continue;
    for (final x in [...systems, ..._oldSystems.keys]) {
      if (s == x.toLowerCase()) return systemName(x);
    }
    if (s == 'drivetrain') return fromDrivetrain(t == group ? name : '');
    for (final (sys, re) in _rules) {
      if (re.hasMatch(s)) return sys;
    }
  }
  return 'General';
}

final _subRules = <(String, RegExp)>[
  ('Ignition', RegExp(r'ignition|coil|spark|plug|distributor|\bmsd\b')),
  ('Fuel', RegExp(r'fuel|carb|injector|pump|tank|enjektör')),
  ('Cooling', RegExp(r'cool|radiator|thermostat|water|fan|soğutma')),
  ('Oil', RegExp(r'\boil\b|\baos\b|air.oil|sump|yağ')),
  ('Exhaust', RegExp(r'exhaust|header|muffler|silencer|catalyst|egzoz')),
  ('Intake', RegExp(r'intake|air ?box|throttle|air filter')),
  ('Timing', RegExp(r'timing|\bims\b|chain|belt')),
  ('Mounts', RegExp(r'engine mount|mounts?\b')),
  ('Block & heads', RegExp(r'block|\bheads?\b|piston|crank|\bcam|valve')),
  ('Clutch', RegExp(r'clutch|flywheel|throwout|debriyaj')),
  ('Shifter', RegExp(r'shift|gear ?stick|gear lever|vites')),
  ('Gearbox', RegExp(r'gearbox|transmission|toploader|\bc4\b|şanzıman')),
  ('Driveshaft', RegExp(r'drive ?shaft|propshaft|\bcv\b|u-?joint')),
  ('Differential', RegExp(r'differential|\bdiff\b')),
  ('Brakes', RegExp(r'brake|caliper|rotor|\bdiscs?\b|\bpads?\b|fren')),
  ('Wheels & tyres', RegExp(r'wheel|tyre|tire|\brims?\b|spacer|jant')),
  ('Steering', RegExp(r'steer|tie rod|rack|direksiyon')),
  ('Suspension', RegExp(r'suspens|shock|strut|spring|damper|bush|arm')),
  ('Battery & charging', RegExp(r'battery|alternator|akü')),
  ('Lighting', RegExp(r'lamp|light|bulb|indicator|sinyal')),
  ('Audio', RegExp(r'radio|audio|speaker')),
  ('Locks & windows', RegExp(r'window motor|\block|regulator')),
  ('Gauges', RegExp(r'gauge|instrument|cluster')),
  ('Paint', RegExp(r'paint|boya|lacquer')),
  ('Glass', RegExp(r'glass|windscreen|windshield')),
  ('Soft top', RegExp(r'soft ?top|hood fabric|cabrio top')),
  ('Seats', RegExp(r'seat|koltuk')),
  ('Dashboard', RegExp(r'dash|torpido|console')),
  ('Documents', RegExp(r'ruhsat|paper|document|registration')),
  ('Insurance', RegExp(r'insur|sigorta|kasko')),
];

/// Best guess of the subcomponent of [system] for a text, or ''.
String subcomponentOf(String system, String text) {
  final s = text.toLowerCase();
  final allowed = subcomponents[system] ?? const [];
  for (final x in allowed) {
    if (RegExp('\\b${RegExp.escape(x.toLowerCase())}\\b').hasMatch(s)) {
      return x;
    }
  }
  for (final (sub, re) in _subRules) {
    if (allowed.contains(sub) && re.hasMatch(s)) return sub;
  }
  return '';
}

/// Groups [items] under their main system only, in [systems] order (audit
/// AUD-18-03): an item that also concerns other systems is listed once,
/// and the others are shown on it as labels, so counts are not doubled.
List<MapEntry<String, List<T>>> groupByMainSystem<T>(
  Iterable<T> items,
  String Function(T) main,
) {
  final g = <String, List<T>>{};
  for (final n in items) {
    g.putIfAbsent(main(n), () => []).add(n);
  }
  return [
    for (final s in systems)
      if (g[s] != null) MapEntry(s, g[s]!),
    for (final e in g.entries)
      if (!systems.contains(e.key)) e,
  ];
}
