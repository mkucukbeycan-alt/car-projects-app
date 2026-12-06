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
  final note = _v(now['note']);
  if (note != old.note && note.isNotEmpty) {
    d.add('note: ${note.length > 160 ? '${note.substring(0, 160)}…' : note}');
  }
  if (d.isEmpty) return null;
  return '$name: ${d.join('; ')}';
}

/// Status and odometer changes of the car itself.
List<String> carChanges(Car old, Map<String, dynamic> now) => [
  if (now.containsKey('status') && _v(now['status']) != old.status.key)
    'Status: ${old.status.label} → ${CarStatus.of(now['status']).label}',
  if (now.containsKey('km') &&
      now['km'] != null &&
      (now['km'] as num).toInt() != old.km)
    'Odometer: ${old.km == null ? '—' : '${old.km} km'} → ${now['km']} km',
];
