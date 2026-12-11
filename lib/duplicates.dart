// Same job twice (v0.29.2): a Work done record pasted from an AI chat
// record ("Paste a record", src 'record') next to the Excel job for the
// same work (Yapılanlar, src 'xlsx'). The paste skips chat jobs only on a
// day that already had an Excel job at the time of pasting, and an Excel
// re-import never looks at pasted jobs, so a pair could slip through.
//
// Nothing here writes. The owner confirms each pair; [mergeTwinUpdate]
// says what a merge writes to the Excel job, and Store.mergeJobTwin
// moves the links and removes the pasted copy in one batch.
import 'format.dart';
import 'hdate.dart';
import 'models.dart';

/// A pasted job and the Excel jobs it may be, best first.
class JobTwin {
  final Job pasted;
  final List<Job> excel; // never empty
  const JobTwin(this.pasted, this.excel);
}

/// Made from a pasted AI chat record.
bool isPastedJob(Job j) => j.src == 'record';

/// Made by the Excel import.
bool isExcelJob(Job j) => j.src == 'xlsx' || j.data['srcKey'] != null;

final _word = RegExp(r'[a-z0-9çğıöşü]{4,}');

Set<String> _words(String s) => {
  for (final m in _word.allMatches(s.toLowerCase())) m[0]!,
};

/// Words the pasted job shares with another job's title, note and lines.
int sharedWords(Job pasted, Job excel) {
  final a = _words('${pasted.title} ${pasted.note}');
  final b = _words(
    [excel.title, excel.note, for (final l in excel.lines) l.item].join(' '),
  );
  return a.intersection(b).length;
}

/// A job with nothing of its own to lose but words: no money lines, no
/// parts, not from the Excel. Pasted chat jobs are like this, and so are
/// jobs typed in the app without costs (v0.29.4).
bool isThinJob(Job j) => !isExcelJob(j) && j.lines.isEmpty && j.parts.isEmpty;

/// Same year and month, for dates where one is known only to the month.
bool _sameMonth(String a, String b) =>
    a.length >= 7 && b.length >= 7 && a.substring(0, 7) == b.substring(0, 7);

/// Jobs that look like a second copy of another job, each with the jobs it
/// may be, best first (most shared words, then the closest day).
///
/// A copy is a thin job ([isThinJob]). It is offered against
/// - an Excel job or a job with lines or parts, up to 3 days apart, or
///   further (up to a month, or the same month when a date is known only
///   to the month) when the two share at least two words;
/// - another thin job sharing at least two words on the same terms, the
///   later one offered as the copy of the earlier.
/// Pairs marked "not the same job" are left out.
List<JobTwin> jobTwins(List<Job> jobs) {
  final out = <JobTwin>[];
  for (final p in jobs) {
    if (!isThinJob(p)) continue;
    final notSame = {for (final x in (p.data['notSame'] as List?) ?? []) '$x'};
    final c = <(Job, int?, int)>[];
    for (final e in jobs) {
      if (identical(e, p) || e.id == p.id || notSame.contains(e.id)) continue;
      final thin = isThinJob(e);
      if (thin) {
        // One direction only: the later record is the copy.
        final later = p.ord != e.ord ? p.ord > e.ord : p.id.compareTo(e.id) > 0;
        if (!later) continue;
        final eNot = {for (final x in (e.data['notSame'] as List?) ?? []) '$x'};
        if (eNot.contains(p.id)) continue;
      }
      final g = dayGap(p.tarih, e.tarih);
      final w = sharedWords(p, e);
      final near = g != null && g <= 3 && !thin;
      final wordy =
          w >= 2 && (g != null ? g <= 31 : _sameMonth(p.tarih, e.tarih));
      if (!near && !wordy) continue;
      c.add((e, g, w));
    }
    if (c.isEmpty) continue;
    c.sort((a, b) {
      final w = b.$3.compareTo(a.$3);
      if (w != 0) return w;
      return (a.$2 ?? 999).compareTo(b.$2 ?? 999);
    });
    out.add(JobTwin(p, [for (final x in c) x.$1]));
  }
  out.sort((a, b) => b.pasted.tarih.compareTo(a.pasted.tarih));
  return out;
}

/// Jobs [j] can be merged into by hand: every other job of the car,
/// closest day first. Only a thin job can be merged away.
List<Job> mergeTargets(Job j, List<Job> jobs) {
  if (!isThinJob(j)) return const [];
  final c = [
    for (final e in jobs)
      if (e.id != j.id) e,
  ];
  int gap(Job e) => dayGap(j.tarih, e.tarih) ?? 99999;
  c.sort((a, b) {
    final g = gap(a).compareTo(gap(b));
    return g != 0 ? g : b.tarih.compareTo(a.tarih);
  });
  return c;
}

/// The line added to the Excel job's note for a merged pasted job.
String twinNote(Job pasted) {
  final from = '${pasted.data['from'] ?? ''}'.trim();
  return [
    'Also recorded as “${pasted.title.trim()}”'
        '${from.isEmpty ? '' : ' ($from record'
                  '${pasted.tarih.isEmpty ? '' : ', ${fmtD(pasted.tarih)}'})'}.',
    if (pasted.note.trim().isNotEmpty) pasted.note.trim(),
  ].join('\n');
}

/// The fields a merge changes on [excel]: the pasted job's wording added
/// to the note, its maintenance links and km taken over when the Excel
/// job has none, and the whole pasted record kept in `mergedFrom`, so
/// nothing it said is lost.
Map<String, dynamic> mergeTwinUpdate(Job excel, Job pasted) {
  final maint = [
    ...excel.maint,
    for (final m in pasted.maint)
      if (!excel.maint.contains(m)) m,
  ];
  return {
    'note': [
      if (excel.note.trim().isNotEmpty) excel.note.trim(),
      twinNote(pasted),
    ].join('\n\n'),
    if (maint.length != excel.maint.length) 'maint': maint,
    if (excel.km == null && pasted.km != null) 'km': pasted.km,
    'mergedFrom': [
      ...((excel.data['mergedFrom'] as List?) ?? const []),
      {'id': pasted.id, ...pasted.data},
    ],
  };
}
