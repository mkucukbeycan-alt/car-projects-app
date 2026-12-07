// Demonstration fixtures for the redesign prototype (redesign branch only).
//
// Nothing here is read from or written to Firebase. The records are
// illustrative: some follow what the owner told us about the cars, many are
// invented to show the layout, and part numbers, prices and dates must not be
// taken as the owner's real records.
//
// Each demo type notes which EXISTING record it stands for, so the review can
// see that the prototype needs no new collections (see the review pack,
// "Existing functionality reuse" and "Proposed database changes").
import '../models.dart' show Car;

/// Necessity and commitment (brief section 3). Stored today as
/// WishItem.must (Must do / not must) and open notebook questions
/// (Under investigation). "Better to do" needs one optional value
/// (proposal DB-1).
enum Need { must, better, wish, investigating }

extension NeedText on Need {
  String get label => switch (this) {
    Need.must => 'Must do',
    Need.better => 'Better to do',
    Need.wish => 'Wishlist',
    Need.investigating => 'Under investigation',
  };
  String get hint => switch (this) {
    Need.must => 'Needed for safety, legality or to keep the car running',
    Need.better => 'Worth doing; no deadline',
    Need.wish => 'May stay here indefinitely',
    Need.investigating => 'Open question; no work is committed',
  };
}

/// Where a part needed for planned work comes from (proposal DB-2).
enum Source { inHand, ordered, local, overseas, atVisit, opportunistic }

extension SourceText on Source {
  String get label => switch (this) {
    Source.inHand => 'In hand',
    Source.ordered => 'Ordered',
    Source.local => 'Buy locally',
    Source.overseas => 'Order from abroad',
    Source.atVisit => 'Workshop supplies at the visit',
    Source.opportunistic => 'When a good one turns up',
  };
}

/// A part or material a piece of work needs. Stands for a line of the
/// planned work's parts (WishItem.parts, today free text; DB-2) linked to an
/// inventory Item once bought.
class DNeed {
  final String name;
  final String partNo;
  final Source source;
  final String quote; // a prospective price, only when comparing options
  final String note;
  const DNeed(
    this.name, {
    this.partNo = '',
    required this.source,
    this.quote = '',
    this.note = '',
  });
  bool get have => source == Source.inHand;
}

/// Planned or wished-for work. Stands for WishItem (status, must, parent
/// package, job link once done).
class DWork {
  final String id;
  final String title;
  final Need need;
  final String system;
  final String when; // timing in plain words (proposal DB-3)
  final List<DNeed> parts;
  final String subject; // subject id, when it belongs to one
  final String note;
  final String stage; // restoration stage it belongs to, if any
  const DWork(
    this.id,
    this.title, {
    required this.need,
    required this.system,
    this.stage = '',
    this.when = '',
    this.parts = const [],
    this.subject = '',
    this.note = '',
  });
  int get partsHave =>
      parts.where((p) => p.have || p.source == Source.ordered).length;
}

/// A maintenance plan line and when it is due. Stands for MaintItem +
/// plan.dart Due (state ok / soon / due).
enum DueState { ok, soon, due }

class DMaint {
  final String item;
  final String due;
  final DueState state;
  final String last;
  final String basis; // Manufacturer / Owner
  const DMaint(
    this.item,
    this.due,
    this.state, {
    this.last = '',
    this.basis = '',
  });
}

/// An open technical question or fault. Stands for an open NoteEntry of kind
/// Question or Diagnostic.
class DInvestigation {
  final String id;
  final String title;
  final String system;
  final String latest; // the latest finding, one line
  final String since;
  final String subject;
  const DInvestigation(
    this.id,
    this.title, {
    required this.system,
    required this.latest,
    required this.since,
    this.subject = '',
  });
}

/// A dated thing that happened. Stands for Job, NoteEntry, CarPhoto and
/// Item changes as the existing timeline already combines them.
class DEvent {
  final String date;
  final String text;
  final String kind; // photo, note, work, purchase, document, measurement
  const DEvent(this.date, this.text, this.kind);
}

class DDoc {
  final String title;
  final String kind;
  final String due; // '' = no renewal
  final bool soon;
  const DDoc(this.title, this.kind, {this.due = '', this.soon = false});
}

class DPhoto {
  final String caption;
  final String role;
  final String date;
  const DPhoto(this.caption, this.role, this.date);
}

/// A step of a restoration sequence. Stands for a restoration project
/// (WishItem.project, ADR-11) and its milestones; no percentages.
class DStage {
  final String name;
  final String state; // done, now, next, later
  final String note;
  const DStage(this.name, this.state, [this.note = '']);
}

/// A technical subject: everything known about one system or problem,
/// brought together. Derived from records that share a system and
/// subcomponent (systems.dart) or are linked to the subject's case record;
/// see proposal DB-4.
class DSubject {
  final String id;
  final String carId;
  final String title;
  final String path; // system > subcomponent
  final String kind; // 'Planned work' or 'Investigation'
  final String summary;
  final String status;
  final List<(String, String)> specs;
  final List<(String, String, String)> findings; // date, text, source
  final List<String> decisions; // decided or open, with the options
  final List<DPhoto> photos;
  final List<DDoc> docs;
  final List<(String, String)> inventory; // item, state
  final List<DNeed> procurement;
  final List<(String, String)> history; // date, work done
  final int privateCosts; // number of linked costs, amounts not shown
  const DSubject({
    required this.id,
    required this.carId,
    required this.title,
    required this.path,
    required this.kind,
    required this.summary,
    required this.status,
    this.specs = const [],
    this.findings = const [],
    this.decisions = const [],
    this.photos = const [],
    this.docs = const [],
    this.inventory = const [],
    this.procurement = const [],
    this.history = const [],
    this.privateCosts = 0,
  });
}

/// One vehicle with everything the prototype shows for it.
class DVehicle {
  final Car car;
  final String role; // one line on the plaque, in plain words
  final String status; // how the car is right now
  final String km;
  final List<DWork> work;
  final List<DMaint> maint;
  final bool carReportsService; // the car's own service indicator
  final List<DInvestigation> investigations;
  final List<DEvent> recent;
  final List<DDoc> docs;
  final List<DStage> stages;
  final List<String> pinned; // dashboard blocks the owner pinned
  final List<String> subjects;
  final List<DPhoto> photos;
  const DVehicle({
    required this.car,
    required this.role,
    required this.status,
    required this.km,
    this.work = const [],
    this.maint = const [],
    this.carReportsService = false,
    this.investigations = const [],
    this.recent = const [],
    this.docs = const [],
    this.stages = const [],
    this.pinned = const [],
    this.subjects = const [],
    this.photos = const [],
  });

  String get id => car.id;
  String get name => car.name;
}

// ---------------------------------------------------------------------------

final porsche = DVehicle(
  car: Car('porsche', {
    'name': 'Porsche 997.1 C4S Cabriolet',
    'make': 'Porsche',
    'model': '911',
    'generation': '997.1 C4S Cabriolet',
    'year': 2007,
    'color': 'BRC metallic',
    'bay': 'asset:porsche_997',
    'condition': 'Running',
  }),
  role: 'Enthusiast car · RWD conversion',
  status: 'On the road · spring service being prepared',
  km: '95,000 km',
  pinned: const ['visit'],
  subjects: const ['porsche-cooling'],
  maint: const [
    DMaint(
      'Engine oil and filter',
      'Due at the spring service (Mar 2027)',
      DueState.soon,
      last: 'Jun 2026',
      basis: 'Owner',
    ),
    DMaint(
      'Brake fluid',
      'Due Mar 2027',
      DueState.soon,
      last: 'Mar 2025',
      basis: 'Manufacturer',
    ),
    DMaint(
      'Spark plugs',
      'Due at the spring service',
      DueState.soon,
      last: 'Unknown',
      basis: 'Manufacturer',
    ),
    DMaint(
      'Convertible top hydraulics check',
      'Due Jun 2027',
      DueState.ok,
      basis: 'Owner',
    ),
    DMaint(
      'Coolant',
      'With the cooling renewal',
      DueState.soon,
      last: 'Unknown',
      basis: 'Owner',
    ),
  ],
  work: const [
    DWork(
      'w1',
      'Spring 2027 major service',
      need: Need.must,
      system: 'Engine',
      when: 'Workshop visit, March 2027',
      parts: [
        DNeed('Kayser air/oil separator (AOS)', source: Source.inHand),
        DNeed('Spark plugs ×6', source: Source.local),
        DNeed(
          'Ignition coils ×6',
          source: Source.overseas,
          quote: 'EU supplier vs local dealer: compare',
        ),
        DNeed('Engine oil 0W-40, 10 L', source: Source.atVisit),
        DNeed('Oil filter', source: Source.atVisit),
        DNeed('Brake fluid', source: Source.atVisit),
      ],
    ),
    DWork(
      'w2',
      'Cooling system renewal',
      need: Need.better,
      system: 'Engine › Cooling',
      when: 'Same visit, if the parts are in hand by February',
      subject: 'porsche-cooling',
      parts: [
        DNeed('Pierburg water pump', source: Source.overseas),
        DNeed('LN Engineering thermostat', source: Source.overseas),
        DNeed('Coolant expansion tank', source: Source.inHand),
        DNeed('Porsche coolant', source: Source.atVisit),
      ],
    ),
    DWork(
      'w3',
      'Radio trim: fit the black trim',
      need: Need.wish,
      system: 'Interior',
      note: 'Black trim bought, kept as a spare',
    ),
    DWork(
      'w4',
      'Genuine hardtop',
      need: Need.wish,
      system: 'Body & exterior',
      when: 'Only if a good one turns up',
      parts: [
        DNeed(
          'Hardtop, colour-matched or repaintable',
          source: Source.opportunistic,
        ),
      ],
    ),
    DWork(
      'w5',
      'Sport Chrono clock',
      need: Need.wish,
      system: 'Interior',
      parts: [DNeed('Sport Chrono dash clock', source: Source.opportunistic)],
    ),
  ],
  investigations: const [
    DInvestigation(
      'i1',
      'Coolant tank seam stained',
      system: 'Engine › Cooling',
      latest: 'No level loss over 600 km; monitoring',
      since: 'Jul 2026',
      subject: 'porsche-cooling',
    ),
  ],
  recent: const [
    DEvent('2 Dec', 'Bought coolant expansion tank', 'purchase'),
    DEvent('18 Nov', 'Photo: coolant tank seam, front left', 'photo'),
    DEvent('17 Aug', 'Sekurit windscreen fitted', 'work'),
  ],
  docs: const [
    DDoc('Insurance (kasko)', 'Insurance', due: 'Renews 14 Apr 2027'),
    DDoc('Inspection', 'Inspection', due: 'Valid to Sep 2027'),
    DDoc('Factory spec sheet', 'Spec sheet'),
  ],
  photos: const [
    DPhoto('Coolant tank seam, front left', 'Condition', '18 Nov 2026'),
    DPhoto('Calipers, VHT gloss clear', 'After', 'Sep 2026'),
    DPhoto('Windscreen, Sekurit stamp', 'Installation proof', '17 Aug 2026'),
    DPhoto('Front spacers 5 mm', 'Part identification', 'Jul 2026'),
  ],
);

final mustang = DVehicle(
  car: Car('mustang', {
    'name': 'Mustang II Ghia',
    'make': 'Ford',
    'model': 'Mustang II Ghia',
    'year': 1974,
    'color': 'Red',
    'bay': 'body:classic',
    'paint': 0xFFC0392B,
    'condition': 'Under restoration',
  }),
  role: 'Restoration project',
  status: 'Under restoration · mechanical completion',
  km: '—',
  pinned: const ['sequence'],
  subjects: const ['mustang-clutch', 'mustang-electrical'],
  stages: const [
    DStage('Body & paint', 'done', 'BRC, agreed-price job'),
    DStage('Mechanical completion', 'now', 'Clutch linkage and cooling open'),
    DStage('Electrical', 'next', 'Harness check before the ignition goes in'),
    DStage('Interior', 'later'),
    DStage('Final assembly & road test', 'later'),
  ],
  work: const [
    DWork(
      'm1',
      'Complete the clutch linkage',
      need: Need.must,
      system: 'Drivetrain › Clutch',
      when: 'Once the fork question is settled',
      subject: 'mustang-clutch',
      stage: 'Mechanical completion',
      parts: [
        DNeed(
          'Clutch fork (V6 / Toploader)',
          source: Source.overseas,
          note: 'Earlier one returned, did not fit',
        ),
        DNeed('Throwout bearing', source: Source.overseas),
        DNeed('Fork pivot ball', source: Source.overseas),
        DNeed('Clutch cable', source: Source.inHand),
      ],
    ),
    DWork(
      'm2',
      'Brake lines and hoses',
      need: Need.must,
      system: 'Chassis › Brakes',
      when: 'Before the first start',
      stage: 'Mechanical completion',
      parts: [
        DNeed('Flexible brake hoses ×3', source: Source.overseas),
        DNeed('Brake pipe 3/16" + fittings', source: Source.local),
      ],
    ),
    DWork(
      'm3',
      'Check the main wiring harness',
      need: Need.must,
      system: 'Electrical',
      when: 'Electrical stage',
      subject: 'mustang-electrical',
      stage: 'Electrical',
    ),
    DWork(
      'm4',
      'Recondition the steering box',
      need: Need.better,
      system: 'Chassis › Steering',
      note: 'Assess first: retain, repair or replace',
    ),
    DWork(
      'm5',
      '302 V8 conversion',
      need: Need.wish,
      system: 'Engine',
      note: 'Postponed; V6 fitted now. MSD ignition already bought for it',
    ),
    DWork(
      'm6',
      'Original Ghia wheel covers',
      need: Need.wish,
      system: 'Body & exterior',
      parts: [DNeed('Ghia wheel covers ×4', source: Source.opportunistic)],
    ),
  ],
  investigations: const [
    DInvestigation(
      'j1',
      'Which clutch fork fits the V6 with the Toploader?',
      system: 'Drivetrain › Clutch',
      latest: 'Bellhousing casting number to be read',
      since: 'Aug 2026',
      subject: 'mustang-clutch',
    ),
    DInvestigation(
      'j2',
      'Ignition and charging wiring',
      system: 'Electrical',
      latest: 'Harness diagram found; two wires unidentified',
      since: 'Oct 2026',
      subject: 'mustang-electrical',
    ),
    DInvestigation(
      'j3',
      'Steering box play',
      system: 'Chassis › Steering',
      latest: 'Measure play at the wheel before deciding',
      since: 'Nov 2026',
    ),
  ],
  recent: const [
    DEvent(
      '5 Dec',
      'Measured: fork pivot to bearing face 98 mm',
      'measurement',
    ),
    DEvent('3 Dec', 'Photo: bellhousing, inside', 'photo'),
    DEvent(
      '28 Nov',
      'Note: harness has two unmarked wires at the bulkhead',
      'note',
    ),
  ],
  docs: const [
    DDoc('1974 Ford shop manual', 'Manual'),
    DDoc('Wiring diagram, Mustang II 1974', 'Manual'),
    DDoc('BRC paint agreement', 'Invoice'),
  ],
  photos: const [
    DPhoto('Bellhousing, inside', 'Part identification', '3 Dec 2026'),
    DPhoto('Bulkhead connector', 'Condition', '28 Nov 2026'),
    DPhoto('Toploader tag', 'Part number', 'Oct 2026'),
    DPhoto('Body after paint', 'After', 'Oct 2026'),
  ],
);

final mercedes = DVehicle(
  car: Car('mercedes', {
    'name': 'Mercedes-Benz E 200 d',
    'make': 'Mercedes-Benz',
    'model': 'E 200 d',
    'color': 'Silver',
    'bay': 'body:sedan',
    'paint': 0xFFC9CDD2,
    'condition': 'Running',
  }),
  role: 'Daily driver',
  status: 'In daily use · nothing open',
  km: '48,200 km',
  carReportsService: true,
  maint: const [
    DMaint(
      'Service (car reports it)',
      'Shown in the car in about 4,300 km',
      DueState.ok,
      last: 'May 2026',
      basis: 'Manufacturer',
    ),
  ],
  recent: const [
    DEvent('12 Oct', 'Slow puncture repaired, front right', 'work'),
    DEvent('20 May', 'Service at the dealer', 'work'),
  ],
  docs: const [
    DDoc(
      'Insurance (kasko)',
      'Insurance',
      due: 'Renews 30 Dec 2026',
      soon: true,
    ),
    DDoc(
      'Traffic insurance',
      'Insurance',
      due: 'Renews 30 Dec 2026',
      soon: true,
    ),
    DDoc('Inspection', 'Inspection', due: 'Valid to Jun 2027'),
    DDoc('Registration (ruhsat)', 'Registration'),
  ],
  photos: const [DPhoto('Tyre repair receipt', 'Receipt', '12 Oct 2026')],
);

final vehicles = [porsche, mustang, mercedes];

DVehicle vehicleById(String id) =>
    vehicles.firstWhere((v) => v.id == id, orElse: () => porsche);

// ---------------------------------------------------------------------------

const subjects = <DSubject>[
  DSubject(
    id: 'porsche-cooling',
    carId: 'porsche',
    title: 'Cooling system renewal',
    path: 'Engine › Cooling',
    kind: 'Planned work · Better to do',
    status:
        'Preparing: 1 of 4 parts in hand. Aim: the March 2027 workshop visit.',
    summary:
        'Preventive renewal of the water pump and thermostat at the spring '
        'service, so the job shares labour with the AOS. The seam stain on '
        'the coolant tank is being watched, not treated as a fault.',
    specs: [
      ('Engine', 'M97/01, 3.8 (as on the build sheet)'),
      ('Coolant', 'Porsche coolant; capacity to verify in the manual'),
      ('Thermostat', 'Factory part; LN low-temperature unit planned'),
      ('Radiators', 'Front left, front centre, front right'),
    ],
    findings: [
      (
        '18 Nov 2026',
        'Tank seam stained, front left. No level loss over 600 km.',
        'Owner',
      ),
      (
        'Jul 2026',
        'Water pump age unknown; no service record shows it replaced.',
        'Records review',
      ),
      (
        'Jul 2026',
        'Temperatures normal on the gauge in summer traffic.',
        'Owner',
      ),
    ],
    decisions: [
      'Decided: replace pump and thermostat with the spring service (shared labour).',
      'Open: tank: replace now or keep watching? (new tank is already in hand)',
    ],
    photos: [
      DPhoto('Coolant tank seam, front left', 'Condition', '18 Nov 2026'),
      DPhoto('Front radiator through the vent', 'Condition', 'Jul 2026'),
      DPhoto('Expansion tank, new, part number', 'Part number', '2 Dec 2026'),
    ],
    docs: [
      DDoc('Parts catalogue: cooling system pages', 'Manual'),
      DDoc('Workshop manual: water pump replacement', 'Manual'),
    ],
    inventory: [('Coolant expansion tank (new)', 'On the workshop shelf')],
    procurement: [
      DNeed(
        'Pierburg water pump',
        source: Source.overseas,
        quote: 'EU shop vs local: compare before Feb',
      ),
      DNeed('LN Engineering thermostat', source: Source.overseas),
      DNeed('Coolant expansion tank', source: Source.inHand),
      DNeed('Porsche coolant', source: Source.atVisit),
    ],
    history: [
      ('Unknown', 'No record of earlier cooling work found in the documents'),
    ],
    privateCosts: 1,
  ),
  DSubject(
    id: 'mustang-clutch',
    carId: 'mustang',
    title: 'Clutch fork and release bearing',
    path: 'Drivetrain › Clutch',
    kind: 'Investigation · blocks "Complete the clutch linkage"',
    status: 'Open: which fork and bearing fit the 2.8 V6 with the Toploader bellhousing.',
    summary:
        'The car runs the 2.8 V6 with a 3-speed Toploader. The fork bought in '
        'August did not fit and was returned. The answer depends on the '
        'bellhousing and the pivot geometry, so measure before buying again.',
    specs: [
      ('Engine', '2.8 V6 (fitted now)'),
      ('Gearbox', '3-speed Toploader, tag read from the case'),
      ('Clutch', 'Cable-operated'),
      ('Pivot to bearing face', '98 mm (measured 5 Dec)'),
    ],
    findings: [
      (
        '5 Dec 2026',
        'Pivot ball to release bearing face: 98 mm.',
        'Measurement',
      ),
      (
        '3 Dec 2026',
        'Bellhousing photographed inside; casting number not yet legible.',
        'Owner',
      ),
      (
        'Aug 2026',
        'Fork bought for the V8 set-up did not fit the pivot; returned.',
        'Owner',
      ),
      (
        'Aug 2026',
        'Gemini and ChatGPT disagree on the fork for this combination.',
        'AI notes',
      ),
    ],
    decisions: [
      'Open: buy a new fork to match, or adapt the pivot? (retain / repair / replace)',
      'Not decided: the 302 V8 stays on the wishlist; this question is for the V6.',
    ],
    photos: [
      DPhoto('Bellhousing, inside', 'Part identification', '3 Dec 2026'),
      DPhoto('Old fork, pivot end', 'Condition', 'Aug 2026'),
      DPhoto('Toploader tag', 'Part number', 'Oct 2026'),
      DPhoto('Pivot measurement', 'Part identification', '5 Dec 2026'),
    ],
    docs: [
      DDoc('1974 Ford shop manual: clutch', 'Manual'),
      DDoc('Toploader identification notes', 'Other'),
    ],
    inventory: [
      ('Clutch cable', 'In hand, not fitted'),
      ('Old clutch fork', 'Off the car, kept for comparison'),
    ],
    procurement: [
      DNeed(
        'Clutch fork (to match the measurement)',
        source: Source.overseas,
        note: 'US supplier',
      ),
      DNeed('Throwout bearing', source: Source.overseas),
      DNeed('Fork pivot ball', source: Source.overseas),
    ],
    history: [
      ('Aug 2026', 'Fork bought and returned (did not fit)'),
      ('Jul 2025', 'V6 refreshed and fitted'),
    ],
    privateCosts: 2,
  ),
  DSubject(
    id: 'mustang-electrical',
    carId: 'mustang',
    title: 'Electrical system',
    path: 'Electrical',
    kind: 'Investigation',
    status: 'Open: two unmarked wires at the bulkhead.',
    summary:
        'Check the main harness before the ignition is wired. The MSD ignition '
        'bought for the V8 stays on the shelf while the V6 is fitted.',
    specs: [
      ('System', '12 V, negative earth'),
      ('Ignition', 'V6 factory ignition fitted; MSD 6AL + coil on the shelf'),
    ],
    findings: [
      ('28 Nov 2026', 'Two unmarked wires at the bulkhead connector.', 'Owner'),
      ('Oct 2026', 'Wiring diagram for the 1974 Mustang II found.', 'Owner'),
    ],
    decisions: ['Open: repair the harness or replace it?'],
    photos: [DPhoto('Bulkhead connector', 'Condition', '28 Nov 2026')],
    docs: [DDoc('Wiring diagram, Mustang II 1974', 'Manual')],
    inventory: [('MSD 6AL ignition and coil', 'On the shelf, for the V8')],
    privateCosts: 1,
  ),
];

DSubject? subjectById(String id) {
  for (final s in subjects) {
    if (s.id == id) return s;
  }
  return null;
}
