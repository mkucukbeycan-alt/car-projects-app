// Part history (Stage 3, R5; board docs 33-35, Gemini doc 34 check 5).
// An inventory item's `history` is append-only: events are added, never
// edited or deleted. A correction or an undone Work done adds a
// `reversed` event that names the event it cancels.
//
// The current state comes from the latest DATED event, never from the
// latest entered one, so a back-dated entry is added to the history only.
// An item recorded before Stage 3 keeps its stored state as a baseline,
// dated at its createdAt; nothing is back-filled. When two events fall in
// the same period with different precision (March 2026 vs 14 March 2026)
// their order is uncertain: the state is then not changed silently.
import 'package:garage_money/garage_money.dart' show todayStr;

import 'hdate.dart';
import 'models.dart';

/// The note on a "fitted" event that a Work done recorded for a part
/// already fitted where it is (owner 2026-12-24): history only, the part's
/// place is never changed by it or by its undoing.
const inPlaceNote = 'already fitted';

/// One event of a part's life.
class PartEvent {
  final String id;
  final String act; // baseline | fitted | removed | reversed
  final String date; // day, month or year (lib/hdate.dart)
  final String car;
  final String slot;
  final String job; // the Work done record that made it, if any
  final String e; // the job's part entry key
  final String state; // resulting item state (removed, baseline)
  final String corrects; // reversed: the event it cancels
  final String note; // split: what it was split from / into
  final String on; // the assembly it is fitted onto (lib/assembly.dart)
  final int seq; // entry order (position in the stored list)

  PartEvent(Map<String, dynamic> m, this.seq)
    : id = '${m['id'] ?? ''}',
      act = '${m['act'] ?? ''}',
      date = '${m['date'] ?? ''}',
      car = '${m['car'] ?? ''}',
      slot = '${m['slot'] ?? ''}',
      job = '${m['job'] ?? ''}',
      e = '${m['e'] ?? ''}',
      state = '${m['state'] ?? ''}',
      corrects = '${m['corrects'] ?? ''}',
      note = '${m['note'] ?? ''}',
      on = '${m['on'] ?? ''}';
}

/// A new event as stored. [id] must be unique in the item's history.
Map<String, dynamic> partEvent({
  required String id,
  required String act,
  required String date,
  String car = '',
  String slot = '',
  String job = '',
  String e = '',
  String state = '',
  String corrects = '',
  String note = '',
  String on = '',
}) => {
  'id': id,
  'act': act,
  'date': date,
  if (car.isNotEmpty) 'car': car,
  if (slot.isNotEmpty) 'slot': slot,
  if (job.isNotEmpty) 'job': job,
  if (e.isNotEmpty) 'e': e,
  if (state.isNotEmpty) 'state': state,
  if (corrects.isNotEmpty) 'corrects': corrects,
  if (note.isNotEmpty) 'note': note,
  if (on.isNotEmpty) 'on': on,
};

/// The baseline of an item recorded before it had a history: its stored
/// state, dated at its creation day (or [today] when that is unknown).
Map<String, dynamic> baselineOf(Item i, {String? today}) => partEvent(
  id: 'base',
  act: 'baseline',
  date: i.createdAt.isNotEmpty ? i.createdAt : (today ?? todayStr()),
  car: i.carId,
  slot: i.slot,
  state: i.state,
  on: i.on,
);

/// Where a date starts, for sorting: 2026 -> 2026-01-01, 2026-03 ->
/// 2026-03-01. An unknown date sorts first.
String periodStart(String date) => switch (precisionOf(date)) {
  DatePrecision.day => date,
  DatePrecision.month => '$date-01',
  DatePrecision.year => '$date-01-01',
  DatePrecision.unknown => '',
};

/// Whether the order of two dates is uncertain: one lies inside the other's
/// coarser period (same year with a year-only date, same month with a
/// month-only date).
bool orderUncertain(String a, String b) {
  final pa = precisionOf(a), pb = precisionOf(b);
  if (pa == pb || pa == DatePrecision.unknown || pb == DatePrecision.unknown) {
    return false;
  }
  final coarse = pa.index < pb.index ? a : b;
  final fine = pa.index < pb.index ? b : a;
  return fine.startsWith(coarse);
}

/// The events that still count (reversals and what they cancel left out),
/// in date order: period start, then entry order.
List<PartEvent> effectiveEvents(List<Map<String, dynamic>> history) {
  final all = [for (final (i, m) in history.indexed) PartEvent(m, i)];
  final cancelled = {
    for (final x in all)
      if (x.act == 'reversed') x.corrects,
  };
  final out = [
    for (final x in all)
      if (x.act != 'reversed' && !cancelled.contains(x.id)) x,
  ];
  out.sort((a, b) {
    final c = periodStart(a.date).compareTo(periodStart(b.date));
    return c != 0 ? c : a.seq.compareTo(b.seq);
  });
  return out;
}

/// The state an event leaves the item in.
class PartState {
  final String state;
  final String car;
  final String slot;
  final String on; // the assembly it is fitted onto, '' = none
  const PartState(this.state, this.car, this.slot, [this.on = '']);
}

PartState stateAfter(PartEvent x) => switch (x.act) {
  'fitted' => PartState('Fitted', x.car, x.slot, x.on),
  // Taken off: it stays with the car only when kept for it (Removed);
  // a spare goes back to the workshop, a sold or scrapped part leaves.
  'removed' => PartState(
    x.state.isEmpty ? 'In stock' : x.state,
    x.state == 'Removed' ? x.car : '',
    '',
  ),
  // 'carried': moved with the assembly it is on (fitted to a car, taken
  // off, sold with it); baseline, state, split, merged: as recorded.
  _ => PartState(x.state.isEmpty ? 'In stock' : x.state, x.car, x.slot, x.on),
};

/// The current state from a history, or null when it cannot be told
/// safely: no events, or the two latest are in an uncertain order.
({PartState? state, bool uncertain}) currentState(
  List<Map<String, dynamic>> history,
) {
  final ev = effectiveEvents(history);
  if (ev.isEmpty) return (state: null, uncertain: false);
  final last = ev.last;
  if (ev.length > 1 && orderUncertain(ev[ev.length - 2].date, last.date)) {
    return (state: null, uncertain: true);
  }
  return (state: stateAfter(last), uncertain: false);
}

/// [i]'s history with [add] appended (and a baseline first, when it had
/// none), and the item fields to write: `history`, plus `state`, `carId`
/// and `slot` only when the latest dated event changes them.
({Map<String, dynamic> update, bool uncertain}) appendEvents(
  Item i,
  List<Map<String, dynamic>> add, {
  String? today,
}) {
  final h = [
    if (i.history.isEmpty) baselineOf(i, today: today),
    ...i.history,
    ...add,
  ];
  final cur = currentState(h);
  final s = cur.state;
  return (
    update: {
      'history': h,
      if (s != null) ...{
        'state': s.state,
        'carId': s.car,
        'slot': s.slot,
        if (s.on.isNotEmpty || i.on.isNotEmpty) 'on': s.on,
      },
    },
    uncertain: cur.uncertain,
  );
}

/// A readable line for an event, e.g. "Fitted · 997 · Front left strut".
String eventLine(
  PartEvent x,
  String Function(String car) carName,
  String Function(String car, String slot) slotName, {
  String Function(String item)? itemName,
}) {
  final where = [
    if (x.car.isNotEmpty) carName(x.car),
    if (x.slot.isNotEmpty) slotName(x.car, x.slot),
  ].join(' · ');
  final onto = x.on.isEmpty ? '' : (itemName?.call(x.on) ?? 'another part');
  final what = switch (x.act) {
    'baseline' => 'Recorded as ${x.state}',
    'fitted' when onto.isNotEmpty => 'Fitted on $onto',
    'fitted' => 'Fitted',
    'removed' => 'Taken off → ${x.state}',
    'state' => 'Set to ${x.state}',
    'split' || 'merged' || 'carried' => x.note,
    _ => x.act,
  };
  return [what, if (where.isNotEmpty) where].join(' · ');
}

/// Events for a change made by hand on the part page (fit, take off, set
/// state), dated [date] (today): appended as they are, with the baseline
/// first when the item had no history yet.
List<Map<String, dynamic>> handEvents(
  Item i, {
  required String act,
  required String date,
  String state = '',
  String car = '',
  String slot = '',
  String on = '',
}) => [
  ...baselineBefore(i, date),
  {
    ...partEvent(
      id: 'h${DateTime.now().microsecondsSinceEpoch}',
      act: act,
      date: date,
      car: car,
      slot: slot,
      state: state,
      on: on,
    ),
    'by': 'hand',
  },
];

/// The day [i] was last fitted, from its history ('' when unknown).
String fittedOn(Item i) {
  final f = effectiveEvents(i.history).where((x) => x.act == 'fitted');
  return f.isEmpty ? '' : f.last.date;
}

/// Can [i] be split into pieces? '' when it can, else why not: only a part
/// in hand (In stock / Ordered) whose price no Work done carries yet.
String whyNotSplit(Item i) {
  if (i.state != 'In stock' && i.state != 'Ordered') {
    return 'it is ${i.state.toLowerCase()}; only a part in stock or ordered '
        'can be split';
  }
  if (i.alloc.isNotEmpty) {
    return 'its price is already carried by a Work done';
  }
  return '';
}

/// Equal shares of [total] for [n] pieces, rounded to cents; the last
/// piece takes the remainder so the shares add up exactly (board doc 35).
List<double?> splitShares(double? total, int n) {
  if (total == null || n < 1) return List.filled(n < 1 ? 0 : n, null);
  final each = (total / n * 100).floor() / 100;
  return [
    for (var k = 0; k < n - 1; k++) each,
    ((total - each * (n - 1)) * 100).round() / 100,
  ];
}

/// The stored rows when [i] is split into pieces named [names] (2 or more)
/// on [date]: the first row updates [i] itself (it keeps its id, photos,
/// links and history); the others are new records with the same purchase,
/// place and details, each with a "split from" event. Owner 2026-12-15.
List<Map<String, dynamic>> splitRows(
  Item i,
  List<String> names, {
  required String date,
}) {
  final n = names.length;
  final shares = splitShares(i.unitCost, n);
  final into = names.join(', ');
  final stamp = DateTime.now().microsecondsSinceEpoch;
  Map<String, dynamic> base(int k) => {
    ...i.toMap(),
    'name': names[k],
    'unitCost': shares[k],
  };
  return [
    {
      ...base(0),
      'history': [
        ...i.history,
        if (i.history.isEmpty) baselineOf(i, today: date),
        partEvent(
          id: 's$stamp',
          act: 'split',
          date: date,
          car: i.carId,
          state: i.state,
          note: 'Split from ${i.name} into $into',
        ),
      ],
    },
    for (var k = 1; k < n; k++)
      {
        ...base(k),
        'createdAt': date,
        'history': [
          partEvent(
            id: 's$stamp',
            act: 'split',
            date: date,
            car: i.carId,
            state: i.state,
            note: 'Split from ${i.name} into $into',
          ),
        ],
      }..remove('alloc'),
  ];
}

/// Suggested names for [n] pieces of [name]: a pair becomes LH and RH
/// ("Door handle, pair" -> "Door handle LH", "Door handle RH"), anything
/// else "name #1" ... "#n".
List<String> splitNames(String name, int n) {
  final pair = RegExp(
    r'[,\s]*\(?\b(pair|set of 2|2 ?pcs|x ?2)\b\)?',
    caseSensitive: false,
  );
  final base = name.replaceAll(pair, '').trim();
  if (n == 2 && pair.hasMatch(name)) return ['$base LH', '$base RH'];
  return [for (var k = 1; k <= n; k++) '$base #$k'];
}

/// The stored fields of [keep] after [gone] is merged into it (one part
/// recorded twice, owner 2026-12-15): [keep]'s own values win, [gone]
/// fills what [keep] lacks (part number, brand, location, purchase, the
/// Work done carrying its share); both histories and notes are kept, with
/// a dated "merged" event.
Map<String, dynamic> mergedItem(Item keep, Item gone, {required String date}) {
  final takeBuy = keep.cost.isEmpty && gone.cost.isNotEmpty;
  final note = [
    if (keep.note.isNotEmpty) keep.note,
    if (gone.note.isNotEmpty && gone.note != keep.note) gone.note,
  ].join('\n');
  return {
    ...keep.toMap(),
    if (keep.partNo.isEmpty) 'partNo': gone.partNo,
    if (keep.brand.isEmpty) 'brand': gone.brand,
    if (keep.location.isEmpty) 'location': gone.location,
    if (keep.loc.isEmpty && gone.loc.isNotEmpty) 'loc': gone.loc,
    if (takeBuy) ...{
      'costCar': gone.costCar,
      'cost': gone.cost,
      'unitCost': gone.unitCost,
      'pb': gone.pb,
      if (gone.xfer.isNotEmpty) 'xfer': gone.xfer,
    },
    if (keep.alloc.isEmpty && gone.alloc.isNotEmpty) 'alloc': gone.alloc,
    'note': note,
    'history': [
      if (keep.history.isEmpty)
        baselineOf(keep, today: date)
      else
        ...keep.history,
      for (final h in gone.history)
        {...h, 'id': 'm${h['id'] ?? ''}', 'from': gone.id},
      partEvent(
        id: 'm${DateTime.now().microsecondsSinceEpoch}',
        act: 'merged',
        date: date,
        car: keep.carId,
        state: keep.state,
        note: 'Merged with ${gone.name} (the same part recorded twice)',
      ),
    ],
  };
}

/// The baseline events needed before an event dated [date] (owner
/// 2026-12-15: a part fitted in September but recorded in December). With
/// no history: the baseline, dated [date] when that is earlier than the
/// record's creation. With a baseline dated after [date]: that baseline is
/// reversed and recorded again at [date], so the new event is not hidden
/// behind "Recorded as In stock" (history stays append-only).
List<Map<String, dynamic>> baselineBefore(Item i, String date) {
  String earlier(String a, String b) =>
      b.isNotEmpty &&
          (a.isEmpty || periodStart(b).compareTo(periodStart(a)) < 0)
      ? b
      : a;
  if (i.history.isEmpty) {
    final b = baselineOf(i, today: date);
    return [
      {...b, 'date': earlier('${b['date']}', date)},
    ];
  }
  final base = effectiveEvents(i.history)
      .where((x) => x.act == 'baseline')
      .firstOrNull;
  if (base == null ||
      date.isEmpty ||
      periodStart(date).compareTo(periodStart(base.date)) >= 0) {
    return const [];
  }
  final stamp = DateTime.now().microsecondsSinceEpoch;
  final old = i.history.firstWhere((m) => m['id'] == base.id);
  return [
    partEvent(
      id: 'r$stamp',
      act: 'reversed',
      date: base.date,
      corrects: base.id,
    ),
    {...old, 'id': 'base$stamp', 'date': date},
  ];
}

/// The events that move event [id] of [i] to [date]: its reversal and the
/// same event again at the new date (owner 2026-12-15: "fitted today" was
/// wrong for a part fitted long ago). Nothing is edited or deleted.
List<Map<String, dynamic>> redateEvents(Item i, String id, String date) {
  final old = i.history.firstWhere((m) => m['id'] == id);
  final stamp = DateTime.now().microsecondsSinceEpoch + 1;
  return [
    partEvent(
      id: 'r$stamp',
      act: 'reversed',
      date: '${old['date'] ?? ''}',
      corrects: id,
    ),
    ...baselineBefore(i, date),
    {...old, 'id': 'h$stamp', 'date': date, 'by': 'hand'},
  ];
}

/// The event of [i]'s current fitting ('' when none recorded).
String lastFitId(Item i) {
  final f = effectiveEvents(i.history).where((x) => x.act == 'fitted');
  return f.isEmpty ? '' : f.last.id;
}
