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
      corrects = '${m['corrects'] ?? ''}';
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
  const PartState(this.state, this.car, this.slot);
}

PartState stateAfter(PartEvent x) => switch (x.act) {
  'fitted' => PartState('Fitted', x.car, x.slot),
  // Taken off: it stays with the car only when kept for it (Removed);
  // a spare goes back to the workshop, a sold or scrapped part leaves.
  'removed' => PartState(
    x.state.isEmpty ? 'In stock' : x.state,
    x.state == 'Removed' ? x.car : '',
    '',
  ),
  _ => PartState(x.state.isEmpty ? 'In stock' : x.state, x.car, x.slot),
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
      if (s != null) ...{'state': s.state, 'carId': s.car, 'slot': s.slot},
    },
    uncertain: cur.uncertain,
  );
}

/// A readable line for an event, e.g. "Fitted · 997 · Front left strut".
String eventLine(
  PartEvent x,
  String Function(String car) carName,
  String Function(String car, String slot) slotName,
) {
  final where = [
    if (x.car.isNotEmpty) carName(x.car),
    if (x.slot.isNotEmpty) slotName(x.car, x.slot),
  ].join(' · ');
  final what = switch (x.act) {
    'baseline' => 'Recorded as ${x.state}',
    'fitted' => 'Fitted',
    'removed' => 'Taken off → ${x.state}',
    'state' => 'Set to ${x.state}',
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
}) => [
  if (i.history.isEmpty) baselineOf(i, today: date),
  {
    ...partEvent(
      id: 'h${DateTime.now().microsecondsSinceEpoch}',
      act: act,
      date: date,
      car: car,
      slot: slot,
      state: state,
    ),
    'by': 'hand',
  },
];

/// The day [i] was last fitted, from its history ('' when unknown).
String fittedOn(Item i) {
  final f = effectiveEvents(i.history).where((x) => x.act == 'fitted');
  return f.isEmpty ? '' : f.last.date;
}
