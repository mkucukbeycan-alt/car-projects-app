// Records kept in Firestore under users/{uid}/garage/{carId}. Field names
// follow the diecast app where they mean the same thing (tarih, tutar, pb).
import 'hdate.dart';
import 'location.dart';
import 'systems.dart';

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
  final Map<String, dynamic> data; // as stored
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
  final String bay; // side-view picture for its bay: URL, asset:name, body:style, or '' = automatic
  // Body colour for the garage picture (ARGB), null = as pictured.
  final int? paint;
  final String generation; // e.g. 997.1
  final String condition; // one of carConditions, or ''
  final double? margin; // profit margin for the asking price, e.g. 0.20
  final int? km; // odometer, latest known
  final String kmTarih; // when that km was read
  final num ord;
  final String importFile; // last Excel file imported into this car
  final String importedAt;
  final List<SpecLine> spec; // factory spec against what is on the car now
  final List<SpecSheet> specSheets; // photos of the factory spec sheet

  /// A few short lines every AI must know about this car, written by the
  /// owner (AI support, 2026-12-17), e.g. "Converted to rear-wheel drive".
  final String aiFacts;

  Car(this.id, Map<String, dynamic> m)
    : data = m,
      name = _s(m['name']),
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
      bay = _s(m['bay']),
      paint = (m['paint'] as num?)?.toInt(),
      generation = _s(m['generation']),
      condition = _s(m['condition']),
      margin = _d(m['margin']),
      km = (m['km'] as num?)?.toInt(),
      kmTarih = _s(m['kmTarih']),
      ord = (m['ord'] as num?) ?? 0,
      importFile = _s(m['importFile']),
      importedAt = _s(m['importedAt']),
      aiFacts = _s(m['aiFacts']),
      spec = [
        if (m['spec'] is List)
          for (final x in m['spec'] as List)
            if (x is Map) SpecLine(Map<String, dynamic>.from(x)),
      ],
      specSheets = [
        if (m['specSheets'] is List)
          for (final x in m['specSheets'] as List)
            if (x is Map) SpecSheet(Map<String, dynamic>.from(x)),
      ];

  String get title => name.isNotEmpty
      ? name
      : [
          if (year != null) '$year',
          make,
          model,
        ].where((x) => x.isNotEmpty).join(' ');

  bool get isSold => status == CarStatus.sold && saleTarih.isNotEmpty;
}

/// How a car is right now.
const carConditions = [
  'Running',
  'Under restoration',
  'Off the road',
  'Stored',
];

/// The lines a spec card starts with.
const specKeys = [
  'Body',
  'Colour',
  'Engine',
  'Gearbox',
  'Drive',
  'Interior',
  'Wheels',
  'Options',
];

/// One line of a car's spec: what the factory built and what it is now.
/// The change date of a Factory vs now line after "Now" was edited to
/// [now] (audit AUD-18-02): an empty "Now" means still original, so the
/// date goes at once, not only on save.
String specChangeDate(String now, String tarih) =>
    now.trim().isEmpty ? '' : tarih;

class SpecLine {
  final String key;
  final String factory;
  final String now; // empty = same as the factory
  final String tarih; // when it changed
  final String note;

  /// Build sheet records the line is about (ADR-6), e.g. AWD → RWD: the
  /// front differential, the front drive shafts, the transfer parts. Their
  /// detail is shown from the records, never typed twice.
  final List<String> parts;

  /// Existing documents, photos or library items that prove it:
  /// `doc:<id>`, `photo:<id>`, `lib:<id>` (lib/screens/evidence.dart).
  final List<String> evidence;

  SpecLine(Map<String, dynamic> m)
    : key = _s(m['key']),
      factory = _s(m['factory']),
      now = _s(m['now']),
      tarih = _s(m['tarih']),
      note = _s(m['note']),
      parts = _l(m['parts']),
      evidence = _l(m['evidence']);
  bool get changed => now.isNotEmpty && now != factory;
  Map<String, dynamic> toMap() => {
    'key': key,
    'factory': factory,
    'now': now,
    'tarih': tarih,
    'note': note,
    if (parts.isNotEmpty) 'parts': parts,
    if (evidence.isNotEmpty) 'evidence': evidence,
  };
}

/// A photo of the factory spec sheet (option sticker, build sheet, report).
class SpecSheet {
  final String url;
  final String thumb;
  final String caption;
  final String mime; // '' or image/jpeg for pictures, application/pdf
  SpecSheet(Map<String, dynamic> m)
    : url = _s(m['url']),
      thumb = _s(m['thumb']),
      caption = _s(m['caption']),
      mime = _s(m['mime']);
  bool get isPdf => mime == 'application/pdf';
  Map<String, dynamic> toMap() => {
    'url': url,
    'thumb': thumb,
    'caption': caption,
    if (mime.isNotEmpty) 'mime': mime,
  };
}

class Cost {
  final String id;
  final Map<String, dynamic> data; // as stored (srcKey, fp, xl: reimport.dart)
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
  final String inv; // 'none': not a part (labour, shipping); '' otherwise

  Cost(this.id, Map<String, dynamic> m)
    : data = m,
      item = _s(m['item']),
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
      row = (m['row'] as num?)?.toInt(),
      inv = _s(m['inv']);
}

/// A planned job and the money set aside for it (the Bütçe sheet).
class Budget {
  final String id;
  final Map<String, dynamic> data; // as stored (srcKey, fp, xl: reimport.dart)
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
  // An agreed (fixed) price with whoever does the job, paid in advances.
  final bool agreed;
  final String who;
  final List<Milestone> steps;

  Budget(this.id, Map<String, dynamic> m)
    : data = m,
      item = _s(m['item']),
      tutar = _d(m['tutar']),
      tutarF = _s(m['tutarF']),
      pb = _s(m['pb']).isEmpty ? 'TL' : _s(m['pb']),
      cancelled = m['cancelled'] == true,
      spentManual = _d(m['spentManual']),
      project = _s(m['project']),
      note = _s(m['note']),
      src = _s(m['src']),
      no = (m['no'] as num?)?.toInt(),
      agreed = m['agreed'] == true,
      who = _s(m['who']),
      steps = [for (final x in _maps(m['steps'])) Milestone(x)];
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

List<Map<String, dynamic>> _maps(Object? v) => [
  if (v is List)
    for (final x in v)
      if (x is Map) Map<String, dynamic>.from(x),
];

/// One job of the maintenance plan (the Bakım_Planı sheet), with when it was
/// done. [done] holds dates (YYYY-MM-DD) or just a year (YYYY).
class MaintItem {
  final String id;
  final Map<String, dynamic> data; // as stored (srcKey, fp, xl: reimport.dart)
  final String item;
  final String group;
  final String every; // the interval as written, e.g. "2 Yılda 1 / 20.000 km"
  final int? years;
  final int? km;
  final List<String> done; // legacy entries; Work done records link instead
  final String note;
  final String src;
  final num ord;

  /// Who set the interval: 'Manufacturer', 'Owner' or '' (not said).
  final String basis;

  /// Done when its condition calls for it (e.g. an oil top-up), not on a
  /// fixed interval.
  final bool condition;

  /// Years it is planned for (the green cells of Bakım_Planı), editable.
  final List<int> planned;

  /// Legacy entries made Work done: "entry→jobId" (can be undone).
  final List<String> doneMoved;

  MaintItem(this.id, Map<String, dynamic> m)
    : data = m,
      item = _s(m['item']),
      group = _s(m['group']),
      every = _s(m['every']),
      years = (m['years'] as num?)?.toInt(),
      km = (m['km'] as num?)?.toInt(),
      done = _l(m['done'])..sort(),
      note = _s(m['note']),
      src = _s(m['src']),
      ord = (m['ord'] as num?) ?? 0,
      basis = maintBases.contains(_s(m['basis'])) ? _s(m['basis']) : '',
      condition = m['condition'] == true,
      doneMoved = _l(m['doneMoved']),
      planned = [
        for (final y in (m['planned'] as List?) ?? const [])
          if (y is num) y.toInt() else ?int.tryParse('$y'),
      ]..sort();

  /// Done entries as (date, km): "2026-09-01|85000", "2026-09-01" or "2025".
  List<(String, int?)> get entries => [
    for (final d in done)
      (
        d.split('|').first,
        d.contains('|') ? int.tryParse(d.split('|')[1]) : null,
      ),
  ];

  String? get lastDone => done.isEmpty ? null : entries.last.$1;
  int? get lastKm {
    for (final e in entries.reversed) {
      if (e.$2 != null) return e.$2;
    }
    return null;
  }
}

const maintBases = ['Manufacturer', 'Owner'];

/// How a done entry is stored: date, and km when known.
String doneEntry(String date, int? km) => km == null ? date : '$date|$km';

/// One line of a job: what was done or fitted, and what it cost.
class JobLine {
  final String item;
  final double? tutar;
  final String pb;
  final List<String> costIds; // ledger costs this line refers to

  /// Part of a linked cost this line takes (R3): cost id -> amount in the
  /// cost's own currency. A cost not listed is taken whole.
  final Map<String, double> shares;

  /// Stage 3: the key (`e`) of the fitted part whose purchase share this
  /// line carries; '' for any other line.
  final String part;
  JobLine(Map<String, dynamic> m)
    : item = _s(m['item']),
      part = _s(m['part']),
      tutar = _d(m['tutar']),
      pb = _s(m['pb']).isEmpty ? 'TL' : _s(m['pb']),
      costIds = _l(m['costIds']),
      shares = {
        if (m['shares'] is Map)
          for (final e in (m['shares'] as Map).entries)
            if (e.value is num) '${e.key}': (e.value as num).toDouble(),
      };

  Map<String, dynamic> toMap() => {
    'item': item,
    'tutar': ?tutar,
    'pb': pb,
    if (costIds.isNotEmpty) 'costIds': costIds,
    if (part.isNotEmpty) 'part': part,
    if (shares.isNotEmpty)
      'shares': {
        for (final e in shares.entries)
          if (costIds.contains(e.key)) e.key: e.value,
      },
  };
}

/// A job done on the car (the Yapılanlar sheet): a date, a title and lines.
class Job {
  final String id;
  final Map<String, dynamic> data; // as stored (srcKey, fp, xl: reimport.dart)
  final String tarih;
  final String title;
  final CostType type; // maintenance or restoration
  final List<JobLine> lines;
  final String note;
  final String src;
  final num ord;

  /// Maintenance plan items this work carried out (ADR-5).
  final List<String> maint;

  /// Odometer when the work was done, when known.
  final int? km;

  /// Stage 3 (R4): parts fitted and removed by this work.
  final List<JobPart> parts;

  /// Car photos of this work, by photo id (owner 2026-12-11).
  final List<String> photos;

  Job(this.id, Map<String, dynamic> m)
    : data = m,
      photos = _l(m['photos']),
      parts = [for (final p in _maps(m['parts'])) JobPart(p)],
      tarih = _s(m['tarih']),
      title = _s(m['title']),
      type = CostType.of(m['type']),
      lines = [for (final l in _maps(m['lines'])) JobLine(l)],
      note = _s(m['note']),
      src = _s(m['src']),
      ord = (m['ord'] as num?) ?? 0,
      maint = _l(m['maint']),
      km = (m['km'] as num?)?.toInt();
}

/// What happens to a part taken off the car (Stage 3).
const removedFates = {
  'spare': 'Keep as spare',
  'kept': 'Kept for this car',
  'sold': 'Sold',
  'discarded': 'Thrown away',
};

/// The item state a removed part goes to, by fate.
String stateOfFate(String fate) => switch (fate) {
  'kept' => 'Removed',
  'sold' => 'Sold',
  'discarded' => 'Scrapped',
  _ => 'In stock',
};

/// One part fitted or removed by a Work done record (Stage 3, R4).
/// [e] is a stable key in the job, never reused.
class JobPart {
  final String e;
  final String act; // 'fitted' | 'removed'
  final String item; // inventory id ('' = a removed part with no record)
  final String slot; // build sheet position
  final String fate; // removed only: a key of [removedFates]
  final String note;

  /// For a discarded part without a record: the build record's place and
  /// fate before, so a reversal restores them.
  final Map<String, dynamic> was;

  /// Where the part goes or came from (lib/location.dart), optional.
  final Map<String, String> loc;

  /// Removed only, for an assembly (engine, gearbox): what happens to a
  /// part fitted on it, by item id, a key of [removedFates]. A part not
  /// named here leaves with the assembly (owner 2026-12-15).
  final Map<String, String> parts;

  JobPart(Map<String, dynamic> m)
    : e = _s(m['e']),
      parts = {
        if (m['with'] is Map)
          for (final x in (m['with'] as Map).entries)
            if (removedFates.containsKey('${x.value}'))
              '${x.key}': '${x.value}',
      },
      loc = locOf(m['loc']),
      act = _s(m['act']) == 'removed' ? 'removed' : 'fitted',
      item = _s(m['item']),
      slot = _s(m['slot']),
      fate = _s(m['fate']),
      note = _s(m['note']),
      was = m['was'] is Map
          ? Map<String, dynamic>.from(m['was'] as Map)
          : const {};

  bool get fitted => act == 'fitted';

  Map<String, dynamic> toMap() => {
    'e': e,
    'act': act,
    if (item.isNotEmpty) 'item': item,
    if (slot.isNotEmpty) 'slot': slot,
    if (!fitted) 'fate': fate.isEmpty ? 'spare' : fate,
    if (note.isNotEmpty) 'note': note,
    if (was.isNotEmpty) 'was': was,
    if (loc.isNotEmpty) 'loc': loc,
    if (!fitted && parts.isNotEmpty) 'with': parts,
  };

  /// Same technical content (a change of any of these is a reversal plus
  /// a new event).
  bool sameAs(JobPart o) =>
      act == o.act &&
      item == o.item &&
      slot == o.slot &&
      fate == o.fate &&
      _sameMap(parts, o.parts);
}

bool _sameMap(Map<String, String> a, Map<String, String> b) =>
    a.length == b.length && a.entries.every((x) => b[x.key] == x.value);

const shelfKinds = [
  'Tool',
  'Cleaner',
  'Paint',
  'Primer',
  'Adhesive',
  'Fluid',
  'Consumable',
  'Other',
];

/// Something on the garage shelf, shared by all cars.
/// `costCar` of a shelf item bought for the garage itself: its `cost` is
/// a garage running cost (users/{uid}/gcosts), not a car's ledger cost.
const garageLedger = '@garage';

class ShelfItem {
  final String id;
  final Map<String, dynamic> data; // as stored
  final String name;
  final String brand;
  final String kind;
  final String qty; // free text: "1 can", "0,5 L"
  final String place;
  final String usedOn; // which cars and jobs used it
  final String note;
  final String costCar; // car whose costs hold the purchase
  final String cost; // the purchase (cost id), '' when not known

  /// When it was used on a car (v0.24.4), oldest first.
  final List<ShelfUse> uses;

  /// The day it ran out or wore out ('' = still on the shelf). Kept, never
  /// deleted, so its purchase and uses stay in the history.
  final String usedUp;

  ShelfItem(this.id, Map<String, dynamic> m)
    : data = m,
      costCar = _s(m['costCar']),
      cost = _s(m['cost']),
      uses = [
        for (final u in (m['uses'] as List?) ?? const [])
          if (u is Map) ShelfUse(Map<String, dynamic>.from(u)),
      ]..sort((a, b) => a.tarih.compareTo(b.tarih)),
      usedUp = _s(m['usedUp']),
      name = _s(m['name']),
      brand = _s(m['brand']),
      kind = _s(m['kind']).isEmpty ? 'Other' : _s(m['kind']),
      qty = _s(m['qty']),
      place = _s(m['place']),
      usedOn = _s(m['usedOn']),
      note = _s(m['note']);

  /// Bought as a garage cost (not on a car's ledger).
  bool get garageBought => costCar == garageLedger && cost.isNotEmpty;

  bool get isUsedUp => usedUp.isNotEmpty;

  /// What its uses charge to cars, in the garage cost's currency.
  double get charged => uses.fold(0.0, (t, u) => t + (u.charge ?? 0));
}

/// One use of a shelf item on a car. [charge]: optional part of a garage
/// cost counted on that car (in the garage cost's currency); blank = the
/// cost stays a garage cost. Counted once: the garage totals leave the
/// charged part out.
class ShelfUse {
  final String id;
  final String tarih;
  final String car;
  final String job; // Work done of that car, optional
  final String note; // e.g. "half a bottle"
  final double? charge;
  final CostType type;

  ShelfUse(Map<String, dynamic> m)
    : id = _s(m['id']),
      tarih = _s(m['tarih']),
      car = _s(m['car']),
      job = _s(m['job']),
      note = _s(m['note']),
      charge = _d(m['charge']),
      type = m['type'] == null ? CostType.maintenance : CostType.of(m['type']);

  Map<String, dynamic> toMap() => {
    'id': id,
    'tarih': tarih,
    'car': car,
    if (job.isNotEmpty) 'job': job,
    if (note.isNotEmpty) 'note': note,
    if (charge != null && charge! > 0) ...{'charge': charge, 'type': type.key},
  };
}

const partStatuses = ['In stock', 'Set aside', 'Fitted', 'For sale', 'Sold'];

/// A spare part: bought, not (yet) on a car.
class SparePart {
  final String id;
  final String name;
  final String partNo;
  final String carId; // empty: for the garage, not one car
  final String status;
  final String place;
  final String note;

  /// The inventory part the owner matched it to by hand ('' = none):
  /// already recorded, so it is not offered for copying (owner 2026-12-15).
  final String copiedTo;

  SparePart(this.id, Map<String, dynamic> m)
    : copiedTo = _s(m['copiedTo']),
      name = _s(m['name']),
      partNo = _s(m['partNo']),
      carId = _s(m['carId']),
      status = _s(m['status']).isEmpty ? partStatuses.first : _s(m['status']),
      place = _s(m['place']),
      note = _s(m['note']);
}

/// Where a physical item is in its life (ADR-1). One state at a time, so
/// an item is never counted both as fitted and as stock.
const itemStates = [
  'Ordered',
  'In stock',
  'Fitted',
  'Removed',
  'For sale',
  'Sold',
  'Scrapped',
  'Lost',
];

/// States in which the item is still yours and not on a car.
const itemStockStates = ['In stock', 'Removed', 'For sale'];

/// One physical object you own: a fuse, a caliper, an engine (ADR-1). It
/// is one record for its whole life: moving it to a car, fitting it,
/// taking it off or selling it changes its fields, never its id, so its
/// purchase, photos and history stay linked. users/{uid}/items.
class Item {
  final String id;
  final String name;
  final String partNo;
  final String brand;
  final String carId; // '' = the workshop, no car
  final String state; // one of itemStates
  final String location; // e.g. "Workshop shelf B"
  final String slot; // build sheet record it is fitted in, while fitted
  final String costCar; // car whose costs hold the purchase
  final String cost; // the purchase (cost id), '' when not known
  final double? unitCost; // share of the purchase; never added to totals
  final String pb; // currency of unitCost
  final String note;
  final String src; // 'purchase', 'spare part', or '' (added by hand)
  final String createdAt;

  /// Stage 3 (R5): what happened to it, append-only, as stored (order of
  /// entry). Read through lib/part_history.dart, never edited.
  final List<Map<String, dynamic>> history;

  /// Stage 3: the Work done record that carries this piece's share of its
  /// purchase ('' = none yet). Set on the first fit only: a refit is a new
  /// technical event, not a new cost (board doc 35).
  final String alloc;

  /// Set when the car it was bought for was sold and its cost moved to
  /// the garage (owner 2026-12-08): {car, cost, date}. The purchase itself
  /// stays in that car's ledger; costCar/cost then name the garage cost.
  final Map<String, dynamic> xfer;

  /// Where it sits on a car, from the fixed list (lib/location.dart).
  final Map<String, String> loc;

  /// "Not sure, check": the owner is not certain of this record yet
  /// (owner 2026-12-08: record only what you know, "not sure" allowed).
  /// Stored only when true.
  final bool unsure;

  /// The part this one is fitted onto ('' = none): an engine, gearbox or
  /// axle is an assembly that other parts are fitted onto (owner
  /// 2026-12-15: the alternator on the SBF 302 V8 in stock). While set,
  /// [carId] follows the assembly's and the part is not a spare. Read
  /// through lib/assembly.dart.
  final String on;

  Item(this.id, Map<String, dynamic> m)
    : name = _s(m['name']),
      on = _s(m['on']),
      unsure = m['unsure'] == true,
      loc = locOf(m['loc']),
      xfer = m['xfer'] is Map
          ? Map<String, dynamic>.from(m['xfer'] as Map)
          : const {},
      history = [
        for (final h in (m['history'] as List?) ?? const [])
          if (h is Map) Map<String, dynamic>.from(h),
      ],
      alloc = _s(m['alloc']),
      partNo = _s(m['partNo']),
      brand = _s(m['brand']),
      carId = _s(m['carId']),
      state = itemStates.contains(_s(m['state'])) ? _s(m['state']) : 'In stock',
      location = _s(m['location']),
      slot = _s(m['slot']),
      costCar = _s(m['costCar']),
      cost = _s(m['cost']),
      unitCost = _d(m['unitCost']),
      pb = _s(m['pb']),
      note = _s(m['note']),
      src = _s(m['src']),
      createdAt = _s(m['createdAt']);

  bool get inStock => itemStockStates.contains(state);
  bool get fitted => state == 'Fitted';

  Map<String, dynamic> toMap() => {
    'name': name,
    'partNo': partNo,
    'brand': brand,
    'carId': carId,
    'state': state,
    'location': location,
    'slot': slot,
    'costCar': costCar,
    'cost': cost,
    'unitCost': unitCost,
    'pb': pb,
    'note': note,
    'src': src,
    'createdAt': createdAt,
    if (history.isNotEmpty) 'history': history,
    if (alloc.isNotEmpty) 'alloc': alloc,
    if (xfer.isNotEmpty) 'xfer': xfer,
    if (loc.isNotEmpty) 'loc': loc,
    if (unsure) 'unsure': true,
    if (on.isNotEmpty) 'on': on,
  };
}

const garageCostKinds = [
  'Rent',
  'Utilities',
  'Insurance',
  'Security',
  'Parts',
  'Tools',
  'Consumables',
  'Other',
];

/// What the garage itself costs: rent, utilities and so on. A monthly cost
/// repeats on the same day each month from [tarih] until [until] or today.
class GarageCost {
  final String id;
  final String item;
  final String kind;
  final double? tutar;
  final String tutarF;
  final String pb;
  final String tarih;
  final bool monthly;
  final String until;
  final String note;

  /// A part's cost moved here when the car it was bought for was sold
  /// (owner 2026-12-08): {car, cost, item, date}. Empty for other costs.
  final Map<String, dynamic> from;
  String get fromCar => _s(from['car']);

  GarageCost(this.id, Map<String, dynamic> m)
    : item = _s(m['item']),
      from = m['from'] is Map
          ? Map<String, dynamic>.from(m['from'] as Map)
          : const {},
      kind = _s(m['kind']).isEmpty ? 'Other' : _s(m['kind']),
      tutar = _d(m['tutar']),
      tutarF = _s(m['tutarF']),
      pb = _s(m['pb']).isEmpty ? 'TL' : _s(m['pb']),
      tarih = _s(m['tarih']),
      monthly = m['monthly'] == true,
      until = _s(m['until']),
      note = _s(m['note']);
}

/// Words a pasted table may use for where a part came from. Old items
/// stored one of these; they are read into maker + tags below.
const buildOrigins = [
  'Original',
  'Original, refinished',
  'Replacement',
  'Aftermarket',
  'Upgrade',
  'Not known',
];

/// Who made the part (one answer).
const buildMakers = [
  'Original', // the car's own factory part
  'Genuine', // maker's part, but not the one the car left the factory with
  'Aftermarket',
  'Replaced, maker unknown',
  'Not known',
];

/// What was done to it (any number).
const buildTags = ['Upgrade', 'Refinished', 'Repaired', 'Modified'];

/// How sure we are of what a build sheet line says.
const confidences = ['Confirmed', 'Hypothesis', 'Unknown'];

/// Where the part is now. Old items may say 'Spare' (= off the car, kept).
const buildPlaces = ['Fitted', 'Off the car', 'Spare'];

/// Places offered in the editor.
const buildWhere = [
  'Fitted',
  'Off the car',
  'Ordered',
  'Planned',
  'Not fitted',
];

/// Installation status, as shown: one of three independent attributes of a
/// part (with originality and verification).
const installStatuses = [
  'Installed',
  'Removed',
  'Spare',
  'Ordered',
  'Planned',
  'Not fitted', // the car does not have it (e.g. an option it never had)
];

/// Originality labels for the stored maker values (values stay as stored).
const makerLabels = {
  'Original': 'Factory original',
  'Genuine': 'OEM replacement',
  'Aftermarket': 'Aftermarket',
  'Replaced, maker unknown': 'Replaced, maker unknown',
  'Not known': 'Not known',
};

/// The one Status list of the part editor (owner 2026-12-17: "Removed /
/// spare" read as taken off, so bought parts were filed there too). Each
/// is a stored place + fate: nothing stored changes, only the words.
const lineStatuses = [
  'On the car',
  'Bought, waiting to fit',
  'Spare (keep)',
  'Taken off',
  'Ordered',
  'Planned',
  "Car doesn't have it",
];

/// What happens to a part taken off the car: stored fate -> shown words.
const takenOffFates = {
  '': 'Keep for now',
  'For sale': 'For sale',
  'Sold': 'Sold',
  'Gone': 'Thrown away',
};

/// The Status shown for stored [place] and [fate].
String partStatusOf(String place, String fate) => switch (place) {
  'Fitted' => 'On the car',
  'Ordered' || 'Planned' => place,
  'Not fitted' => "Car doesn't have it",
  'Spare' => 'Spare (keep)',
  _ => switch (fate) {
    'Waiting to be fitted' => 'Bought, waiting to fit',
    'Keep as spare' => 'Spare (keep)',
    _ => 'Taken off',
  },
};

/// The stored place + fate for Status [s]; [fate] is kept when it is a
/// taken-off fate and [s] is 'Taken off'.
(String, String) placeFateOf(String s, String fate) => switch (s) {
  'On the car' => ('Fitted', ''),
  'Bought, waiting to fit' => ('Off the car', 'Waiting to be fitted'),
  'Spare (keep)' => ('Off the car', 'Keep as spare'),
  'Taken off' => ('Off the car', takenOffFates.containsKey(fate) ? fate : ''),
  "Car doesn't have it" => ('Not fitted', ''),
  _ => (s, ''),
};

/// What happens to a part that is off the car.
const buildFates = [
  'Waiting to be fitted',
  'Keep as spare',
  'For sale',
  'Sold',
  'Gone',
];

/// One line of a car's build sheet: what is actually there, against the
/// factory original. Grouped by unit ("Engine: 2.8 V6", "Gearbox").
class BuildItem {
  final String id;
  final String unit;
  final String name;
  final String number; // casting or part numbers as read
  final String maker; // one of buildMakers
  final List<String> tags; // from buildTags
  final String confidence; // one of confidences
  final String place; // one of buildWhere
  final String fate; // one of buildFates, or '' (only when off the car)
  final String note;
  final String photoRefs; // photo file names from elsewhere, e.g. OneDrive
  final String src;
  final num ord;
  final String system; // one of systems: picked, or guessed from unit/name
  final List<String> also; // other systems it belongs to
  final String brand; // manufacturer, e.g. Bilstein
  final String position; // e.g. Front left
  final String fittedOn; // installed, YYYY-MM-DD or ''
  final String removedOn; // removed, YYYY-MM-DD or ''
  final String catRef; // catalogue reference: page, diagram, PET number
  final List<String> items; // physical items fitted here (ADR-1)
  /// 'fact' for a record about the car that is not a part (an engine
  /// number, a colour it once had), 'group' for a sub-level of the parts
  /// map (a folder such as "Lighting", owner 2026-12-18), else ''.
  final String kind;

  /// The line this part is fitted on (the V6 engine for its timing
  /// cover), or ''. It comes off the car with that line.
  final String on;

  /// The stored system is still the old "Drivetrain": [system] is a guess
  /// until the owner confirms it.
  final bool oldSystem;

  /// True if it belongs to [sys], as its main system or as an extra one.
  bool inSystem(String sys) => system == sys || also.contains(sys);

  /// A fact about the car or about the line it is [on], not a part.
  bool get isFact => kind == 'fact';

  /// A sub-level of the parts map (owner 2026-12-18: "Lighting",
  /// "Cooling system"): a folder that holds parts, not a part. It has no
  /// status; its other fields are kept, so it can be a part again.
  bool get isGroup => kind == 'group';

  /// The subcomponent guessed from the detail and name, e.g. "Ignition".
  String get subcomponent => subcomponentOf(system, '$unit $name');

  /// Taken off the car (removed or kept as a spare).
  bool get isOff => place == 'Off the car';

  /// Known to be absent: the car does not have it (e.g. an option it
  /// never had). A record of a fact, not a physical part: it is never
  /// counted as installed, spare or inventory.
  bool get isAbsent => !isGroup && place == 'Not fitted';

  /// A physical part (fitted, off the car, ordered or planned).
  bool get isPart => !isAbsent && !isFact && !isGroup;

  /// Installed, Removed, Spare, Ordered or Planned.
  String get installStatus => switch (place) {
    'Fitted' => 'Installed',
    'Ordered' || 'Planned' || 'Not fitted' => place,
    _ =>
      fate == 'Keep as spare' || fate == 'Waiting to be fitted'
          ? 'Spare'
          : 'Removed',
  };

  /// "Factory original", "OEM replacement · Modified"…
  String get originality => [makerLabels[maker] ?? maker, ...tags].join(' · ');

  BuildItem._(
    this.id,
    Map<String, dynamic> m, {
    required this.maker,
    required this.tags,
    required this.place,
    required this.fate,
  }) : unit = _s(m['unit']),
       name = _s(m['name']),
       number = _s(m['number']),
       confidence = confidences.contains(_s(m['confidence']))
           ? _s(m['confidence'])
           : 'Unknown',
       note = _s(m['note']),
       photoRefs = _s(m['photoRefs']),
       src = _s(m['src']),
       ord = (m['ord'] as num?) ?? 0,
       system = systemName(_s(m['system']), _words(m)).isNotEmpty
           ? systemName(_s(m['system']), _words(m))
           : systemOf(_s(m['unit']), _s(m['name'])),
       also = alsoSystems(m['also'], '', _words(m)),
       kind = switch (_s(m['kind'])) {
         'fact' => 'fact',
         'group' => 'group',
         _ => '',
       },
       on = _s(m['on']),
       oldSystem = namesDrivetrain(m),
       brand = _s(m['brand']),
       position = _s(m['position']),
       fittedOn = _s(m['fittedOn']),
       removedOn = _s(m['removedOn']),
       catRef = _s(m['catRef']),
       items = _l(m['items']);

  factory BuildItem(String id, Map<String, dynamic> m) {
    final old = _s(m['origin']);
    final hasNew = buildMakers.contains(_s(m['maker']));
    final maker = hasNew
        ? _s(m['maker'])
        : switch (old) {
            'Original' || 'Original, refinished' => 'Original',
            'Aftermarket' || 'Upgrade' => 'Aftermarket',
            'Replacement' => 'Replaced, maker unknown',
            _ => 'Not known',
          };
    final tags = hasNew
        ? [
            for (final t in _l(m['tags']))
              if (buildTags.contains(t)) t,
          ]
        : [
            if (old == 'Upgrade') 'Upgrade',
            if (old == 'Original, refinished') 'Refinished',
          ];
    final p = _s(m['place']);
    final place = switch (p) {
      'Off the car' || 'Spare' => 'Off the car',
      'Ordered' || 'Planned' || 'Not fitted' => p,
      _ => 'Fitted',
    };
    final f = _s(m['fate']);
    final fate = place != 'Off the car'
        ? ''
        : buildFates.contains(f)
        ? f
        : p == 'Spare'
        ? 'Keep as spare'
        : '';
    return BuildItem._(
      id,
      m,
      maker: maker,
      tags: tags,
      place: place,
      fate: fate,
    );
  }

  /// "Aftermarket · Upgrade", for lists and the change history.
  String get origin => [maker, ...tags].join(' · ');

  /// "Fitted", "Off the car", or "Off the car: For sale".
  String get where => fate.isEmpty ? place : '$place: $fate';

  /// The Status in plain words, as the editor offers it: "On the car",
  /// "Bought, waiting to fit", "Taken off: for sale"…
  String get status {
    final s = partStatusOf(place, fate);
    if (s != 'Taken off' || fate.isEmpty) return s;
    return 'Taken off: ${(takenOffFates[fate] ?? fate).toLowerCase()}';
  }

  bool get changed =>
      (maker != 'Original' && maker != 'Not known') ||
      tags.contains('Upgrade') ||
      tags.contains('Modified');
}

/// What a photo is evidence of.
const photoRoles = [
  'Part identification',
  'Condition',
  'Before',
  'During',
  'After',
  'Installation proof',
  'Part number',
  'Receipt',
];

/// Older purpose names, read as the new ones.
const _oldPhotoRoles = {
  'Overall': 'Condition',
  'ID / number': 'Part number',
  'Progress': 'During',
  'Fitted': 'Installation proof',
  'Problem': 'Condition',
};

String photoRoleOf(String r) =>
    photoRoles.contains(r) ? r : (_oldPhotoRoles[r] ?? 'Condition');

/// A photo of a car. It can show several build sheet items; one with no
/// items is in the inbox, waiting to be tagged.
/// [ps] by when each scene was taken, else uploaded: newest first, or
/// oldest first. Equal dates keep upload order (newest upload first).
List<CarPhoto> sortPhotosByDate(
  Iterable<CarPhoto> ps, {
  bool oldestFirst = false,
}) {
  final out = [...ps];
  int cmp(CarPhoto a, CarPhoto b) {
    final c = histSortKey(b.when).compareTo(histSortKey(a.when));
    return c != 0 ? c : b.tarih.compareTo(a.tarih);
  }

  out.sort((a, b) => oldestFirst ? cmp(b, a) : cmp(a, b));
  return out;
}

class CarPhoto {
  final String id;
  final String url;
  final String thumb;
  final String role;
  final String tarih;
  final String caption;
  final List<String> items; // build sheet records it shows
  final List<String> parts; // physical items it shows (ADR-1)
  final Map<String, String> roles; // per part: purpose when not [role]
  final String taken; // capture date, as exact as known; '' unknown

  /// The purpose of this photo for part [id] (a build sheet record or an
  /// item): its own purpose there, else the photo's purpose. One stored
  /// photo can be After for the steering wheel and Before for the dash.
  String roleFor(String id) => roles[id] ?? role;

  /// Purposes it has for anything: its own and every per-part one.
  Set<String> get allRoles => {role, ...roles.values};

  /// When the scene was photographed if known, else when it was uploaded.
  String get when => taken.isNotEmpty ? taken : tarih;

  CarPhoto(this.id, Map<String, dynamic> m)
    : url = _s(m['url']),
      parts = _l(m['parts']),
      roles = {
        if (m['roles'] is Map)
          for (final e in (m['roles'] as Map).entries)
            if (photoRoles.contains(photoRoleOf('${e.value}')))
              '${e.key}': photoRoleOf('${e.value}'),
      },
      taken = _s(m['taken']),
      thumb = _s(m['thumb']),
      role = photoRoleOf(_s(m['role'])),
      tarih = _s(m['tarih']),
      caption = _s(m['caption']),
      items = _l(m['items']),
      system = systemName(_s(m['system']), _photoWords(m)),
      also = alsoSystems(
        m['also'],
        systemName(_s(m['system']), _photoWords(m)),
        _photoWords(m),
      ),
      partNo = _s(m['partNo']),
      note = _s(m['note']),
      leaveOut = m['leaveOut'] == true,
      done = m['done'] == true,
      orig = _s(m['orig']),
      origThumb = _s(m['origThumb']);

  /// The picture as first uploaded, kept when it was cropped or turned
  /// (owner 2026-12-10), so the edit can be undone. '' when never edited.
  final String orig, origThumb;
  bool get edited => orig.isNotEmpty;

  /// UX-02: the owner chose to keep this photo out of presentation mode
  /// (for example a plate or a face in the picture). Shown everywhere else.
  final bool leaveOut;

  /// The owner marked it sorted without linking it to anything (v0.31.0,
  /// owner 2026-12-12: 500 photos, which ones are done?).
  final bool done;

  final String system; // one of systems, or '' when not picked
  final List<String> also; // other systems it belongs to

  /// True if it belongs to [sys], as its main system or as an extra one.
  bool inSystem(String sys) => system == sys || also.contains(sys);
  final String partNo; // part number seen on the part
  final String note; // what the photo proves

  bool get inInbox =>
      items.isEmpty && parts.isEmpty && system.isEmpty && caption.isEmpty;
}

const noteKinds = ['Decision', 'Diagnostic', 'Question', 'Change', 'Note'];

/// Rejected (AI support, 2026-12-17): an idea that was dropped, kept so no
/// AI suggests it again (vision doc: rejected hypotheses are history).
const noteStatuses = ['Open', 'Settled', 'Rejected'];

/// [NoteEntry.src] of a line the owner accepted from an AI's answer.
const aiSrc = 'ai';

/// [NoteEntry.src] of a saved assistant chat.
const chatSrc = 'ai-chat';

/// The car's notebook: decisions and why, diagnostic findings, open
/// questions and plain notes, often summarised from AI chats.
class NoteEntry {
  final String id;
  final String kind; // one of noteKinds
  final String tarih; // YYYY-MM-DD, YYYY-MM or empty
  final String title;
  final String group; // system or area, e.g. "Battery", "Engine"
  final String why;
  final String alt; // alternatives rejected
  final String outcome;
  final String confidence; // one of confidences
  final String status; // one of noteStatuses
  final String from; // where it came from: ChatGPT, Gemini, me…
  final String src;

  /// When the owner approved it, for a line brought back from an AI chat
  /// (YYYY-MM-DD); '' for entries he wrote himself.
  final String approved;

  /// For a line saved from an AI chat: what was asked and the AI's whole
  /// reply, as pasted (owner 2026-12-22); '' otherwise.
  final String question;
  final String answer;
  bool get rejected => status == 'Rejected';

  /// A whole assistant chat he kept to read again: [answer] holds it all.
  /// Nothing in it is approved, so no AI is told it as a record.
  bool get isChat => src == chatSrc;

  /// A line from an AI's answer. Accepting it makes it the owner's
  /// decision; whether what it says is true is [confidence].
  bool get isAi => src == aiSrc;

  NoteEntry(this.id, Map<String, dynamic> m)
    : kind = noteKinds.contains(_s(m['kind'])) ? _s(m['kind']) : 'Note',
      tarih = _s(m['tarih']),
      title = _s(m['title']),
      group = _s(m['group']),
      why = _s(m['why']),
      alt = _s(m['alt']),
      outcome = _s(m['outcome']),
      // Lines saved from an AI answer were stored as "Confirmed" until
      // 2027-01-01, as if they were proven. They count as confirmed only
      // when the owner said so himself.
      confidence =
          _s(m['src']) == aiSrc &&
              m['checked'] != true &&
              _s(m['confidence']) == 'Confirmed'
          ? 'Unknown'
          : confidences.contains(_s(m['confidence']))
          ? _s(m['confidence'])
          : 'Unknown',
      status = noteStatuses.contains(_s(m['status']))
          ? _s(m['status'])
          : 'Settled',
      from = _s(m['from']),
      src = _s(m['src']),
      approved = _s(m['approved']),
      question = _s(m['question']),
      answer = _s(m['answer']),
      system = systemName(_s(m['system']), _noteWords(m)).isNotEmpty
          ? systemName(_s(m['system']), _noteWords(m))
          : systemOf(_s(m['group']), _s(m['title'])),
      also = alsoSystems(m['also'], '', _noteWords(m)),
      task = m['task'] == true;

  final String system; // one of systems: picked, or guessed from group/title
  final bool task; // counts as outstanding work while open
  final List<String> also; // other systems it belongs to

  /// True if it belongs to [sys], as its main system or as an extra one.
  bool inSystem(String sys) => system == sys || also.contains(sys);

  bool get open => status == 'Open';
}

const wishStatuses = ['Open', 'Planned', 'In progress', 'Done', 'Dropped'];

/// Set only by the duplicate review (ADR-10): the item was combined into
/// another one. Kept, never deleted; hidden from To do and progress.
const wishMerged = 'Merged';

/// Statuses of work still to do: the wishlist (Open) and planned work.
const wishActive = {'Open', 'Planned', 'In progress'};

/// Something planned or wanted for the car: must-do jobs and nice-to-haves.
/// Necessity levels (DB-1), stored key -> label.
const needLevels = {
  'must': 'Must do',
  'better': 'Better to do',
  'wish': 'Wishlist',
};
final needKeys = needLevels.keys.toSet();

/// Kinds of timing (DB-3), stored key -> label.
const whenKinds = {
  'visit': 'Next workshop visit',
  'season': 'A season',
  'opportunistic': 'When the chance comes',
  'date': 'By a date',
};

class WishItem {
  final String id;
  final Map<String, dynamic> data; // as stored
  final String title;
  final bool must;
  final String why;
  final String parts;
  final String note;
  final String status; // one of wishStatuses
  final String budget; // id of a budget line, if priced
  final String from;
  final String src;
  final num ord;

  /// The Work done record that completed it (ADR-5).
  final String job;

  /// Seen in the review of imported records and kept as it is.
  final bool reviewed;

  /// The work package it belongs to (ADR-10; one level only).
  final String parent;

  /// Set when combined into another item (status Merged).
  final String mergedInto;

  /// Items the owner reviewed as different work (not suggested again).
  final List<String> distinct;

  /// A restoration project (ADR-11): its tasks are the milestones.
  final bool project;

  /// Effort of a milestone in days (ADR-11); null = not estimated (1 day).
  final double? effort;

  /// Necessity (DB-1): 'must', 'better' or 'wish'. Read from [must] when
  /// not stored; every save writes `must` in step with it.
  final String need;

  /// Timing (DB-3): free text ("before the spring service"), its kind
  /// (one of [whenKinds] or ''), and an optional due date in the
  /// historical-date format (day, month or year).
  final String when;
  final String whenKind;
  final String due;

  /// A work package that is a workshop visit (DB-3).
  final bool visit;

  bool get better => need == 'better';

  /// Stage 3 (DB-2): parts this work needs, as stored.
  List<PartNeed> get needs => [
    for (final n in (data['needs'] as List?) ?? const [])
      if (n is Map) PartNeed(Map<String, dynamic>.from(n)),
  ];

  /// Stage 3: what this work waits for: (kind 'note' | 'wish', id).
  List<(String, String)> get waitFor => [
    for (final w in (data['waitFor'] as List?) ?? const [])
      if (w is Map && '${w['id'] ?? ''}'.isNotEmpty)
        ('${w['kind'] ?? 'wish'}' == 'note' ? 'note' : 'wish', '${w['id']}'),
  ];

  /// Car photos of this work while it is planned or under way, by photo
  /// id (owner 2026-12-15). Recording it as Work done carries them over.
  List<String> get photos => _l(data['photos']);

  /// Expenses already paid for this work while it is planned (owner
  /// 2026-12-19: parts bought ahead). Same shape as Work done lines; they
  /// move to the Work done record when the item is recorded as done.
  List<JobLine> get lines => [for (final l in _maps(data['lines'])) JobLine(l)];

  /// Stage 3: on a project, each milestone waits for the earlier ones.
  bool get sequential => data['sequential'] == true;

  /// Stage 3: the owner says no parts are needed (readiness can be Ready).
  bool get partsNone => data['partsNone'] == true;
  bool get active => wishActive.contains(status);
  bool get merged => status == wishMerged;

  WishItem(this.id, Map<String, dynamic> m)
    : data = m,
      parent = _s(m['parent']),
      mergedInto = _s(m['mergedInto']),
      distinct = _l(m['distinct']),
      project = m['project'] == true,
      effort = _d(m['effort']),
      need = needKeys.contains(_s(m['need']))
          ? _s(m['need'])
          : (m['must'] == true ? 'must' : 'wish'),
      when = _s(m['when']),
      whenKind = whenKinds.containsKey(_s(m['whenKind']))
          ? _s(m['whenKind'])
          : '',
      due = _s(m['due']),
      visit = m['visit'] == true,
      job = _s(m['job']),
      reviewed = m['reviewed'] == true,
      title = _s(m['title']),
      must = m['must'] == true,
      why = _s(m['why']),
      parts = _s(m['parts']),
      note = _s(m['note']),
      status =
          wishStatuses.contains(_s(m['status'])) ||
              _s(m['status']) == wishMerged
          ? _s(m['status'])
          : 'Open',
      budget = _s(m['budget']),
      from = _s(m['from']),
      src = _s(m['src']),
      ord = (m['ord'] as num?) ?? 0;
}

/// One part a piece of work needs (Stage 3, DB-2). Availability is never
/// stored here: it is read live from the linked inventory items.
class PartNeed {
  final String k; // stable key in the work item, never reused
  final String name;
  final String partNo;
  final int qty;
  final String route; // overseas | local | workshop | opportunistic | ''
  final List<String> items; // inventory ids allocated to this need
  final String shelf; // a shelf item (not reserved)
  final String fit; // ok | unsure | no | '' (not checked)
  final String note;

  PartNeed(Map<String, dynamic> m)
    : k = _s(m['k']),
      name = _s(m['name']),
      partNo = _s(m['partNo']),
      qty = ((m['qty'] as num?)?.toInt() ?? 1).clamp(1, 999),
      route = _s(m['route']),
      items = _l(m['items']),
      shelf = _s(m['shelf']),
      fit = _s(m['fit']),
      note = _s(m['note']);

  Map<String, dynamic> toMap() => {
    'k': k,
    'name': name,
    if (partNo.isNotEmpty) 'partNo': partNo,
    if (qty != 1) 'qty': qty,
    if (route.isNotEmpty) 'route': route,
    if (items.isNotEmpty) 'items': items,
    if (shelf.isNotEmpty) 'shelf': shelf,
    if (fit.isNotEmpty) 'fit': fit,
    if (note.isNotEmpty) 'note': note,
  };
}

const needRoutes = {
  '': 'Not decided',
  'local': 'Buy locally',
  'overseas': 'Order from abroad',
  'workshop': 'Workshop supplies it',
  'opportunistic': 'When one turns up',
};

const fitLabels = {
  '': 'Fit not checked',
  'ok': 'Fits',
  'unsure': 'Fit unsure',
  'no': 'Does not fit',
};

/// A step of an agreed-price deal, e.g. "Primer" or "Paint", with what is
/// due at it.
class Milestone {
  final String name;
  final double? tutar;
  final bool done;
  Milestone(Map<String, dynamic> m)
    : name = _s(m['name']),
      tutar = _d(m['tutar']),
      done = m['done'] == true;
  Map<String, dynamic> toMap() => {
    'name': name,
    'tutar': ?tutar,
    if (done) 'done': true,
  };
}

/// Kinds of paper kept for a car.
const docKinds = [
  'Registration',
  'Insurance',
  'Inspection',
  'Spec sheet',
  'Invoice',
  'Manual',
  'Other',
];

/// Every document kind, car papers and library references together
/// (ADR-9: one store). Stored values are kept as they are.
const allDocKinds = [
  'Registration',
  'Insurance',
  'Inspection',
  'Invoice',
  'Spec sheet',
  'Manual',
  "Owner's manual",
  'Workshop manual',
  'Parts catalogue',
  'Wiring diagram',
  'Technical bulletin',
  referenceKind,
  'Other',
];

/// The only kinds of document the in-app assistant is told about and can
/// open. Registration, insurance, inspection, invoices and unsorted papers
/// are never offered to an AI (owner 2027-01-01).
const technicalDocKinds = [
  'Spec sheet',
  'Manual',
  "Owner's manual",
  'Workshop manual',
  'Parts catalogue',
  'Wiring diagram',
  'Technical bulletin',
];

/// A document as a car sees it: registration (ruhsat), insurance,
/// inspection, invoices, manuals. A PDF or a picture (or a web link), with
/// the dates that matter. Since ADR-9 it normally lives in the garage
/// library ([fromLib]) and is linked to this car; older ones still sit in
/// the car's own documents until they are copied across.
class CarDoc {
  final String id;
  final Map<String, dynamic> data; // as stored
  final String kind; // one of allDocKinds
  final String title;
  final String url;
  final String thumb; // pictures only
  final String mime; // application/pdf, image/jpeg
  final String link; // web address (library items)
  final String tarih; // issued, YYYY-MM-DD or ''
  final String due; // valid until / next due, YYYY-MM-DD or ''
  final String note;
  final List<String> cars; // library: linked cars
  final bool fromLib; // stored in the garage library

  CarDoc(this.id, Map<String, dynamic> m, {this.fromLib = false})
    : data = m,
      kind = allDocKinds.contains(_s(m['kind'])) ? _s(m['kind']) : 'Other',
      title = _s(m['title']),
      url = _s(m['url']),
      thumb = _s(m['thumb']),
      mime = _s(m['mime']),
      link = _s(m['link']),
      tarih = _s(m['tarih']),
      due = _s(m['due']),
      note = _s(m['note']),
      cars = _l(m['cars']);

  bool get isPdf => mime == 'application/pdf';

  /// True when an AI can read its pages: a stored PDF or picture.
  bool get isReadable =>
      url.isNotEmpty && (isPdf || mime.isEmpty || mime.startsWith('image/'));
  String get name => title.isEmpty ? kind : title;

  /// Days until [due] from [today] (negative = overdue), or null.
  int? daysLeft(DateTime today) {
    final d = DateTime.tryParse(due);
    if (d == null) return null;
    return d.difference(DateTime(today.year, today.month, today.day)).inDays;
  }
}

/// What a library item is.
const libraryKinds = [
  "Owner's manual",
  'Workshop manual',
  'Parts catalogue',
  'Wiring diagram',
  'Technical bulletin',
  'Other',
];

/// A picture or web page kept to look things up (a colour render, a
/// part-identification site): reference material, never a fact about the
/// car and never one of its photos (owner 2026-12-17).
const referenceKind = 'Reference';

/// A manual, parts catalogue or other reference in the garage library:
/// a PDF or picture stored here, or a link to it on the web. It can be
/// linked to cars and a system; with no car it belongs to the garage.
class LibraryItem {
  final String id;
  final Map<String, dynamic> data; // as stored
  final String kind; // one of allDocKinds
  final String title;
  final String url; // stored file
  final String thumb; // pictures only
  final String mime; // application/pdf, image/jpeg
  final String link; // a web address instead of (or as well as) a file
  final List<String> cars; // car ids; empty = whole garage
  final String system; // one of systems, or ''
  final String note;
  final String tarih; // issued, YYYY-MM-DD or ''
  final String due; // valid until, YYYY-MM-DD or ''

  /// Links (ADR-9): build sheet / inventory parts, Work done or planned
  /// work, Factory vs now lines, shelf tools.
  final List<String> parts, jobs, spec, tools;

  /// Where it was copied from: 'garage/{car}/docs/{id}', or ''.
  final String legacy;

  LibraryItem(this.id, Map<String, dynamic> m)
    : data = m,
      tarih = _s(m['tarih']),
      due = _s(m['due']),
      parts = _l(m['parts']),
      jobs = _l(m['jobs']),
      spec = _l(m['spec']),
      tools = _l(m['tools']),
      legacy = _s(m['legacy']),
      kind = allDocKinds.contains(_s(m['kind'])) ? _s(m['kind']) : 'Other',
      title = _s(m['title']),
      url = _s(m['url']),
      thumb = _s(m['thumb']),
      mime = _s(m['mime']),
      link = _s(m['link']),
      cars = _l(m['cars']),
      system = _s(m['system']) == oldDrivetrain
          ? systemName(oldDrivetrain, '${_s(m['title'])} ${_s(m['note'])}')
          : _s(m['system']),
      note = _s(m['note']);

  bool get isPdf => mime == 'application/pdf';
  bool get hasFile => url.isNotEmpty;

  /// A stored picture (shown in the app); other files (PDF, DWG…) are
  /// opened or downloaded outside it.
  bool get isPicture => hasFile && (mime.isEmpty || mime.startsWith('image/'));

  /// The file's own name, for files other than pictures and PDFs.
  String get fileName => _s(data['fileName']);
  String get name => title.isEmpty ? kind : title;

  /// Reference material (picture or link), not a fact about the car.
  bool get isReference => kind == referenceKind;

  /// Names of deleted cars it was linked to (kept when a car is deleted).
  List<String> get formerCars => [
    for (final f in (data['formerCars'] as List?) ?? const [])
      if (f is Map) '${f['name'] ?? ''}',
  ];
}

// The record's own words, to read an old "Drivetrain" as Engine,
// Transmission or Driveline (lib/systems.dart).
String _words(Map<String, dynamic> m) => '${_s(m['unit'])} ${_s(m['name'])}';
String _photoWords(Map<String, dynamic> m) =>
    '${_s(m['caption'])} ${_s(m['note'])}';
String _noteWords(Map<String, dynamic> m) =>
    '${_s(m['group'])} ${_s(m['title'])}';
