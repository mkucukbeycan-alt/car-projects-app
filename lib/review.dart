// Review of maintenance records (ADR-5, ADR-8): pure rules, no Firestore.
// Nothing here changes a record. It only proposes; you choose, one record
// at a time.
import 'models.dart';

String _fold(String s) => s
    .toLowerCase()
    .replaceAll('ı', 'i')
    .replaceAll('ğ', 'g')
    .replaceAll('ü', 'u')
    .replaceAll('ş', 's')
    .replaceAll('ö', 'o')
    .replaceAll('ç', 'c')
    .replaceAll('İ', 'i');

final _doneWords = RegExp(
  r'\b(top[- ]?up|topped|added|replaced|changed|renewed|fitted|installed|'
  r'serviced|done|completed|ekle|eklendi|takviye|degisti|degistirildi|'
  r'yapildi|takildi|yenilendi)\b',
);
final _quantity = RegExp(r'\b\d+([.,]\d+)?\s*(l|lt|litre|liter|ml)\b');
final _date = RegExp(r'\b(19|20)\d{2}\b|\b\d{1,2}[./]\d{1,2}[./]\d{2,4}\b');

/// A wishlist item that reads like something already done (an event), e.g.
/// "Oil top-up 0.5 L" from an AI record: a candidate for Work done.
bool looksDone(WishItem w) {
  if (!w.active || w.reviewed) return false;
  final t = _fold('${w.title} ${w.why} ${w.note}');
  final hits = [
    _doneWords.hasMatch(t),
    _quantity.hasMatch(t),
    _date.hasMatch(_fold(w.title)),
  ].where((x) => x).length;
  return hits >= 1 && (_doneWords.hasMatch(t) || _quantity.hasMatch(t));
}

/// Words of four letters or more, folded: what two records share.
Set<String> words(String s) => {
  for (final m in RegExp(r'[a-z0-9]{4,}').allMatches(_fold(s))) m[0]!,
};

/// Maintenance items that [text] probably means, best first: the oil top-up
/// item for "Oil top-up 0.5 L", never the oil change unless it says change.
List<MaintItem> suggestMaint(String text, List<MaintItem> items) {
  final w = words(text);
  final scored = [
    for (final m in items)
      (m, words(m.item).intersection(w).length + (m.condition ? 0.5 : 0)),
  ].where((x) => x.$2 >= 1).toList()..sort((a, b) => b.$2.compareTo(a.$2));
  return [for (final (m, _) in scored) m];
}

/// A Work done record that probably is the same service as legacy entry
/// [date] of [m]: same day, or same year and a shared word. Never one that
/// already links to [m].
Job? suggestJob(MaintItem m, String date, List<Job> jobs) {
  final w = words(m.item);
  final year = date.length >= 4 ? date.substring(0, 4) : '';
  Job? best;
  var bestScore = 0;
  for (final j in jobs) {
    if (j.maint.contains(m.id) || year.isEmpty) continue;
    if (!j.tarih.startsWith(year)) continue;
    final shared = words(
      '${j.title} ${[for (final l in j.lines) l.item].join(' ')}',
    ).intersection(w).length;
    final score = shared * 2 + (j.tarih == date && date.length > 4 ? 3 : 0);
    if (shared > 0 && score > bestScore) {
      best = j;
      bestScore = score;
    }
  }
  return best;
}

/// The legacy done entries still to review: (item, stored entry).
List<(MaintItem, String)> legacyEntries(List<MaintItem> items) => [
  for (final m in items)
    for (final e in m.done) (m, e),
];

/// Fields a Work done record made by "move to Work done" has.
const _madeJobFields = {
  'tarih',
  'title',
  'type',
  'lines',
  'maint',
  'km',
  'note',
  'src',
  'ord',
};

/// Why the Work done record [j], made when tick [entry] of [m] was moved,
/// must not be deleted on undo (audit ARC-04); empty when it is still
/// exactly as it was made and nothing links to it. [linkedFrom] counts the
/// other records that point at it (wishes, library items, other ticks).
List<String> keepMovedJobReasons(
  Job j,
  MaintItem m,
  String entry, {
  int linkedFrom = 0,
}) {
  final date = entry.split('|').first;
  final km = entry.contains('|') ? int.tryParse(entry.split('|')[1]) : null;
  const notes = {
    'From the maintenance plan (ticked in Bakım_Planı).',
    'From the maintenance plan.',
  };
  return [
    if (j.src != 'migrated') 'not made by the move',
    if (j.tarih != date) 'date changed',
    if (j.title != m.item) 'title changed',
    if (j.lines.isNotEmpty) 'lines added',
    if (j.maint.length != 1 || j.maint.first != m.id)
      'linked to other maintenance items',
    if (j.km != km) 'km changed',
    if (!notes.contains(j.note)) 'note changed',
    if (j.type != CostType.maintenance) 'type changed',
    if (j.data.keys.any((k) => !_madeJobFields.contains(k)))
      'more details added',
    if (linkedFrom > 0) 'other records link to it',
  ];
}
