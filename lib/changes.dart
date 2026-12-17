// What changed on a car, in words, for the automatic history in the
// notebook. Pure functions, so they are easy to test.
import 'models.dart';

String _v(Object? v) => v == null ? '' : '$v'.trim();

/// "Fitted → Off the car; number 5 mm → 10 mm", or null when nothing that
/// matters changed. [old] is null for a new item.
String? buildChange(BuildItem? old, Map<String, dynamic> now) {
  final name = _v(now['name']);
  final n = BuildItem('', now);
  if (old == null) {
    final bits = [
      n.where,
      if (n.number.isNotEmpty) n.number,
      if (n.origin != 'Not known') n.origin,
    ].where((s) => s.isNotEmpty);
    return 'Added $name${bits.isEmpty ? '' : ' (${bits.join(', ')})'}';
  }
  final d = <String>[];
  void cmp(String label, String a, String b) {
    if (a == b) return;
    d.add(
      label.isEmpty
          ? '${a.isEmpty ? '—' : a} → ${b.isEmpty ? '—' : b}'
          : '$label ${a.isEmpty ? '—' : a} → ${b.isEmpty ? '—' : b}',
    );
  }

  cmp('', old.where, n.where);
  cmp('number', old.number, n.number);
  cmp('', old.origin, n.origin);
  cmp('', old.confidence, n.confidence);
  cmp('name', old.name, name);
  cmp('unit', old.unit, _v(now['unit']));
  cmp('system', old.system, n.system);
  cmp('maker', old.brand, n.brand);
  cmp('position', old.position, n.position);
  cmp('installed', old.fittedOn, n.fittedOn);
  cmp('removed', old.removedOn, n.removedOn);
  cmp('catalogue', old.catRef, n.catRef);
  final note = _v(now['note']);
  if (note != old.note && note.isNotEmpty) {
    d.add('note: ${note.length > 160 ? '${note.substring(0, 160)}…' : note}');
  }
  if (d.isEmpty) return null;
  return '$name: ${d.join('; ')}';
}

/// What changed on the spec card: "Spec: Drive 4WD → RWD (factory 4WD)".
List<String> specChanges(List<SpecLine> old, List<SpecLine> now) {
  final before = {for (final l in old) l.key: l};
  final out = <String>[];
  for (final l in now) {
    final b = before[l.key];
    final was = b == null ? '' : (b.now.isEmpty ? b.factory : b.now);
    final is_ = l.now.isEmpty ? l.factory : l.now;
    if (b != null && b.factory != l.factory && l.factory.isNotEmpty) {
      out.add(
        'Spec: ${l.key} factory ${b.factory.isEmpty ? '—' : b.factory} → '
        '${l.factory}',
      );
    }
    if (was != is_ && (b != null || l.changed)) {
      out.add(
        'Spec: ${l.key} ${was.isEmpty ? '—' : was} → '
        '${is_.isEmpty ? '—' : is_}'
        '${l.changed && l.factory.isNotEmpty ? ' (factory ${l.factory})' : ''}',
      );
    }
  }
  return out;
}

/// Status and odometer changes of the car itself.
List<String> carChanges(Car old, Map<String, dynamic> now) => [
  if (now['spec'] is List)
    ...specChanges(old.spec, [
      for (final x in now['spec'] as List)
        SpecLine(Map<String, dynamic>.from(x as Map)),
    ]),
  if (now.containsKey('status') && _v(now['status']) != old.status.key)
    'Status: ${old.status.label} → ${CarStatus.of(now['status']).label}',
  if (now.containsKey('km') &&
      now['km'] != null &&
      (now['km'] as num).toInt() != old.km)
    'Odometer: ${old.km == null ? '—' : '${old.km} km'} → ${now['km']} km',
  if (now.containsKey('aiFacts') && _v(now['aiFacts']) != old.aiFacts.trim())
    'Car facts for AI updated',
];
