// Body styles for cars with no picture of their own: nine side views from
// the MK's Garage silhouette library (assets/garage/body_*.png), all facing
// left on the same wheel line, repainted in the car's colour.
import 'models.dart';

const bodyStyles = {
  'classic': 'Classic coupe',
  'sports': 'Sports car',
  'cabriolet': 'Cabriolet',
  'sedan': 'Sedan',
  'hatchback': 'Hatchback',
  'suv': 'SUV',
  'pickup': 'Pickup',
  'truck': 'Truck',
  'wagon': 'Station wagon',
};

/// A good guess at a car's body style from its name, model and year.
String bodyStyleOf(Car c) {
  final s =
      '${c.name} ${c.make} ${c.model} '
              '${c.spec.where((l) => l.key == 'Body').map((l) => '${l.now} ${l.factory}').join(' ')}'
          .toLowerCase();
  bool has(String re) => RegExp(re).hasMatch(s);
  if (has(r'cabrio|convertible|spyder|spider|roadster|targa')) {
    return 'cabriolet';
  }
  if (has(r'pick-?up|hilux|ranger|f-?150|amarok|navara')) return 'pickup';
  if (has(r'truck|lorry|van\b')) return 'truck';
  if (has(r'wagon|estate|kombi|touring|avant|variant')) return 'wagon';
  if (has(r'suv|4x4|jeep|land ?cruiser|cayenne|range rover|x5|g-?class')) {
    return 'suv';
  }
  if (has(r'hatch|golf|polo|corsa|fiesta|clio|civic')) return 'hatchback';
  if (has(r'sedan|saloon|limousine')) return 'sedan';
  if ((c.year ?? 2000) < 1985) return 'classic';
  if (has(r'911|99[1-7]|cayman|boxster|ferrari|lamborghini|corvette|gt\b')) {
    return 'sports';
  }
  return 'sedan';
}

/// Paint colours to pick from: name and ARGB.
const paintColours = <(String, int)>[
  ('Black', 0xFF2A2C30),
  ('White', 0xFFF2F2F0),
  ('Silver', 0xFFC4C8CC),
  ('Grey', 0xFF7A7F86),
  ('Red', 0xFFD0262B),
  ('Dark red', 0xFF7E1518),
  ('Orange', 0xFFE8731C),
  ('Yellow', 0xFFF2C21B),
  ('Racing green', 0xFF1F5A3A),
  ('Green', 0xFF3E8E41),
  ('Light blue', 0xFF5DA8E0),
  ('Blue', 0xFF1F4FA8),
  ('Dark blue', 0xFF16264F),
  ('Brown', 0xFF6B4226),
  ('Beige', 0xFFD8C7A2),
];

/// The paint of a colour written in words ("Grey", "BRC metallic red"),
/// when it names one of [paintColours]; the longest matching name wins.
int? namedPaint(String colour) {
  final t = colour.toLowerCase();
  for (final (name, v) in paintColours.reversed) {
    if (t.contains(name.toLowerCase())) return v;
  }
  return null;
}
