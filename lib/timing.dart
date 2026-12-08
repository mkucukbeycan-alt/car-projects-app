// Timing of planned work (Stage 2, DB-3): a kind, free text and an
// optional due date in the historical-date format. A date known only to
// the month or the year is due at the END of that period, so a year-only
// date never creates a precise deadline (owner, 7 Dec 2026). Work to do
// "when the chance comes" is never overdue.
import 'format.dart' show fmtD;
import 'hdate.dart';
import 'models.dart';

/// The last day [due] can mean, or null when there is no usable date.
DateTime? dueEnd(String due) {
  final t = due.trim();
  switch (precisionOf(t)) {
    case DatePrecision.day:
      return DateTime.parse(t);
    case DatePrecision.month:
      final y = int.parse(t.substring(0, 4)), m = int.parse(t.substring(5, 7));
      return DateTime(y, m + 1, 0);
    case DatePrecision.year:
      return DateTime(int.parse(t), 12, 31);
    case DatePrecision.unknown:
      return null;
  }
}

/// Active, dated, not opportunistic, and past the end of its due period.
bool wishOverdue(WishItem w, DateTime today) {
  if (!w.active || w.merged || w.whenKind == 'opportunistic') return false;
  final end = dueEnd(w.due);
  final d = DateTime(today.year, today.month, today.day);
  return end != null && d.isAfter(end);
}

/// One short line for lists: kind or text, and the due date.
String whenLine(WishItem w) => [
  if (w.when.isNotEmpty)
    w.when
  else if (w.whenKind.isNotEmpty)
    whenKinds[w.whenKind]!,
  if (w.due.isNotEmpty && w.whenKind != 'opportunistic') 'by ${fmtD(w.due)}',
].join(' · ');
