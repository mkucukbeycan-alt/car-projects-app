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
  final sys = systemName('${raw['sys'] ?? ''}');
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
