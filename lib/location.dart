// Where a part sits on a car (owner 2026-12-08: parts matter; locations
// are one fixed, universal list, optional, for finding things). A location
// is a system and one of its subcomponents from lib/systems.dart, with an
// optional side. Nothing is typed, so a typo never makes a new location.
import 'systems.dart';

const sides = [
  'Front left',
  'Front right',
  'Rear left',
  'Rear right',
  'Front',
  'Rear',
  'Left',
  'Right',
];

/// A stored location map {sys, sub, side}, kept only with a known system.
Map<String, String> locOf(Object? raw) {
  if (raw is! Map) return const {};
  final sys = systemName('${raw['sys'] ?? ''}', '${raw['sub'] ?? ''}');
  if (sys.isEmpty) return const {};
  final sub = '${raw['sub'] ?? ''}';
  final side = '${raw['side'] ?? ''}';
  return {
    'sys': sys,
    if ((subcomponents[sys] ?? const []).contains(sub)) 'sub': sub,
    if (sides.contains(side)) 'side': side,
  };
}

/// "Chassis › Suspension · Front left", or '' for none.
String locText(Map<String, String> l) {
  if (l.isEmpty) return '';
  final s = [l['sys'], if (l['sub'] != null) l['sub']].join(' › ');
  return l['side'] == null ? s : '$s · ${l['side']}';
}

/// A first guess from a part's name ("Strut mount" → Chassis ›
/// Suspension), for the picker to start from; never stored by itself.
Map<String, String> guessLoc(String name) {
  final sys = systemOf('', name);
  if (sys.isEmpty || sys == 'General') return const {};
  final sub = subcomponentOf(sys, name);
  return {'sys': sys, if (sub.isNotEmpty) 'sub': sub};
}

/// A side read from words ("Front tyres" → Front, "LH rear lamp" → Rear
/// left), '' when none.
String sideOf(String text) {
  final t = text.toLowerCase();
  final front = RegExp(r'\bfront\b|\bön\b').hasMatch(t);
  final rear = RegExp(r'\brear\b|\barka\b').hasMatch(t);
  final left = RegExp(r'\bleft\b|\blh\b|\bsol\b').hasMatch(t);
  final right = RegExp(r'\bright\b|\brh\b|\bsağ\b').hasMatch(t);
  final fr = front == rear ? '' : (front ? 'Front' : 'Rear');
  final lr = left == right ? '' : (left ? 'left' : 'right');
  if (fr.isEmpty) {
    return lr.isEmpty ? '' : '${lr[0].toUpperCase()}${lr.substring(1)}';
  }
  return lr.isEmpty ? fr : '$fr $lr';
}

/// The location of a build sheet position (system, unit, name, position):
/// what a part fitted there without a location of its own is shown and
/// searched under (owner 2026-12-15: front tyres fitted as "Front tyres"
/// had no location, rear tyres had one).
Map<String, String> locOfPosition({
  required String system,
  required String unit,
  required String name,
  String position = '',
}) {
  final sys = systemName(system, '$unit $name').isNotEmpty
      ? systemName(system, '$unit $name')
      : systemOf(unit, name);
  if (sys.isEmpty || sys == 'General') return const {};
  final sub = subcomponentOf(sys, '$unit $name');
  final side = sides.contains(position) ? position : sideOf('$position $name');
  return {
    'sys': sys,
    if (sub.isNotEmpty) 'sub': sub,
    if (side.isNotEmpty) 'side': side,
  };
}
