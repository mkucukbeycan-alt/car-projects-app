// Records kept in Firestore under users/{uid}/garage/{carId}. Field names
// follow the diecast app where they mean the same thing (tarih, tutar, pb).

/// Where a car is now.
enum CarStatus {
  garage('garage', 'In the garage'),
  forSale('forSale', 'For sale'),
  sold('sold', 'Sold');

  final String key;
  final String label;
  const CarStatus(this.key, this.label);

  static CarStatus of(Object? v) =>
      values.firstWhere((s) => s.key == v, orElse: () => garage);
}

/// Why money was spent. Classified by the reason for the job: worn or failed
/// parts replaced like for like are maintenance; anything that restores or
/// improves the car is restoration & upgrade. The purchase itself is apart.
enum CostType {
  maintenance('maintenance', 'Maintenance'),
  restoration('restoration', 'Restoration & Upgrade'),
  purchase('purchase', 'Purchase');

  final String key;
  final String label;
  const CostType(this.key, this.label);

  static CostType of(Object? v) =>
      values.firstWhere((s) => s.key == v, orElse: () => restoration);
}

String _s(Object? v) => v == null ? '' : '$v'.trim();
double? _d(Object? v) => v is num ? v.toDouble() : null;
List<String> _l(Object? v) => [
  if (v is List)
    for (final x in v)
      if (_s(x).isNotEmpty) _s(x),
];

class Car {
  final String id;
  final String name;
  final String make;
  final String model;
  final int? year;
  final String plate;
  final String vin;
  final String color;
  final CarStatus status;
  final String currency; // 'USD' or 'EUR': what this car's costs are shown in
  final double faiz; // deposit interest for this car's money
  final double stopaj;
  final String saleTarih;
  final double? saleTutar;
  final String salePb;
  final List<String> projects; // tags such as "V8"
  final String notes;
  final String photo; // picture URL
  final String thumb; // square thumbnail URL
  final String logo; // brand logo slug picked by hand; empty = from make
  final num ord;
  final String importFile; // last Excel file imported into this car
  final String importedAt;

  Car(this.id, Map<String, dynamic> m)
    : name = _s(m['name']),
      make = _s(m['make']),
      model = _s(m['model']),
      year = (m['year'] as num?)?.toInt(),
      plate = _s(m['plate']),
      vin = _s(m['vin']),
      color = _s(m['color']),
      status = CarStatus.of(m['status']),
      currency = m['currency'] == 'EUR' ? 'EUR' : 'USD',
      faiz = _d(m['faiz']) ?? .4,
      stopaj = _d(m['stopaj']) ?? .12,
      saleTarih = _s(m['saleTarih']),
      saleTutar = _d(m['saleTutar']),
      salePb = _s(m['salePb']).isEmpty ? 'TL' : _s(m['salePb']),
      projects = _l(m['projects']),
      notes = _s(m['notes']),
      photo = _s(m['photo']),
      thumb = _s(m['thumb']),
      logo = _s(m['logo']),
      ord = (m['ord'] as num?) ?? 0,
      importFile = _s(m['importFile']),
      importedAt = _s(m['importedAt']);

  String get title => name.isNotEmpty
      ? name
      : [
          if (year != null) '$year',
          make,
          model,
        ].where((x) => x.isNotEmpty).join(' ');

  bool get isSold => status == CarStatus.sold && saleTarih.isNotEmpty;
}

class Cost {
  final String id;
  final String item;
  final double? tutar;
  final String tutarF; // formula text as typed, e.g. "=6.15*1.0635"
  final String pb; // TL, USD, EUR
  final String tarih; // YYYY-MM-DD
  final CostType type;
  final String project; // tag, e.g. "V8"; empty for none
  final String budget; // id of the budget line it counts against
  final String note;
  final String src; // "xlsx" when it came from an Excel import
  final int? no; // the No column of the sheet
  final int? row; // sheet row it came from

  Cost(this.id, Map<String, dynamic> m)
    : item = _s(m['item']),
      tutar = _d(m['tutar']),
      tutarF = _s(m['tutarF']),
      pb = _s(m['pb']).isEmpty ? 'TL' : _s(m['pb']),
      tarih = _s(m['tarih']),
      type = CostType.of(m['type']),
      project = _s(m['project']),
      budget = _s(m['budget']),
      note = _s(m['note']),
      src = _s(m['src']),
      no = (m['no'] as num?)?.toInt(),
      row = (m['row'] as num?)?.toInt();
}

/// A planned job and the money set aside for it (the Bütçe sheet).
class Budget {
  final String id;
  final String item;
  final double? tutar; // planned amount
  final String tutarF;
  final String pb;
  final bool cancelled; // zeroed in the sheet ("=6000*0")
  final double? spentManual; // spent typed by hand, not linked to costs
  final String project;
  final String note;
  final String src;
  final int? no;

  Budget(this.id, Map<String, dynamic> m)
    : item = _s(m['item']),
      tutar = _d(m['tutar']),
      tutarF = _s(m['tutarF']),
      pb = _s(m['pb']).isEmpty ? 'TL' : _s(m['pb']),
      cancelled = m['cancelled'] == true,
      spentManual = _d(m['spentManual']),
      project = _s(m['project']),
      note = _s(m['note']),
      src = _s(m['src']),
      no = (m['no'] as num?)?.toInt();
}

/// A first guess for a new cost from its description; always editable.
/// Routine service words point to maintenance, everything else to
/// restoration & upgrade.
CostType? guessType(String item) {
  final s = item.toLowerCase();
  if (s.trim() == 'araç' || s.contains('purchase')) return CostType.purchase;
  const maint = [
    'bakım',
    'yağ',
    'filtre',
    'fren balata',
    'muayene',
    'sigorta',
    'lastik',
    'akü',
    'antifriz',
    'service',
    'oil',
    'filter',
    'brake pad',
    'tyre',
    'tire',
    'battery',
    'inspection',
    'insurance',
    'wiper',
    'silecek',
  ];
  for (final w in maint) {
    if (s.contains(w)) return CostType.maintenance;
  }
  return null;
}
