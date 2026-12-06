// The 8 systems of a car. Parts, notes, jobs and photos all use this one
// short list, so things are easy to find. The old free-text groups ("Doors",
// "Cooling", "Engine: 2.8 V6") stay as a detail and are mapped here.
import 'package:material_ui/material_ui.dart';

const systems = [
  'Body & paint',
  'Interior',
  'Engine',
  'Drivetrain',
  'Suspension & steering',
  'Brakes & wheels',
  'Electrical',
  'Papers & general',
];

const systemIcons = <String, IconData>{
  'Body & paint': Icons.format_paint_outlined,
  'Interior': Icons.event_seat_outlined,
  'Engine': Icons.settings_outlined,
  'Drivetrain': Icons.settings_input_component_outlined,
  'Suspension & steering': Icons.tune,
  'Brakes & wheels': Icons.album_outlined,
  'Electrical': Icons.bolt_outlined,
  'Papers & general': Icons.description_outlined,
};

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
    'Brakes & wheels',
    RegExp(
      r'brake|caliper|rotor|\bdiscs?\b|\bpads?\b|wheel|tyre|tire|\brims?\b|'
      r'spacer|\bhub|\blug|fren|jant|lastik|balata',
    ),
  ),
  (
    'Suspension & steering',
    RegExp(
      r'suspens|steer|shock|strut|spring|damper|bush|control arm|wishbone|'
      r'sway|anti-roll|ball joint|tie rod|steering rack|alignment|geometr|'
      r'coilover|süspansiyon|direksiyon|amortisör',
    ),
  ),
  (
    'Drivetrain',
    RegExp(
      r'gearbox|transmission|\btrans\b|clutch|flywheel|differential|\bdiff\b|'
      r'axle|drive ?shaft|propshaft|\bcv\b|transfer|4wd|awd|rwd|toploader|'
      r'\bc4\b|tiptronic|bellhousing|throwout|şanzıman|debriyaj|diferansiyel',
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
    'Body & paint',
    RegExp(
      r'body|paint|rust|panel|bumper|fender|\bwing|bonnet|hood|\bboot|trunk|'
      r'door|glass|windscreen|windshield|window|roof|soft ?top|seal|chrome|'
      r'badge|emblem|mirror|weld|sill|floor|kaporta|boya|trim',
    ),
  ),
  (
    'Papers & general',
    RegExp(
      r'paper|document|ruhsat|insur|sigorta|kasko|registration|\bvin\b|'
      r'inspection|muayene|\btax|vergi|plate|plaka|general|history|purchase',
    ),
  ),
];

/// Best guess of the system for a group or unit name, falling back to the
/// item's own name. Unknown things go to "Papers & general".
String systemOf(String group, [String name = '']) {
  for (final t in [group, name]) {
    final s = t.toLowerCase();
    if (s.isEmpty) continue;
    for (final x in systems) {
      if (s == x.toLowerCase()) return x;
    }
    for (final (sys, re) in _rules) {
      if (re.hasMatch(s)) return sys;
    }
  }
  return 'Papers & general';
}
