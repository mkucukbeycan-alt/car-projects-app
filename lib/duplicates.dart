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

/// Words the pasted job shares with an Excel job's title and lines.
int sharedWords(Job pasted, Job excel) {
  final a = _words('${pasted.title} ${pasted.note}');
  final b = _words(
    [excel.title, for (final l in excel.lines) l.item].join(' '),
  );
  return a.intersection(b).length;
}

/// Pasted jobs that sit on the day of an Excel job, or one day either
/// side, each with its Excel candidates (most shared words first, then the
/// closest day). Left out: pasted jobs with money lines or parts (they
/// were worked on in the app), and pairs marked "not the same job".
List<JobTwin> jobTwins(List<Job> jobs) {
  final excel = [
    for (final j in jobs)
      if (isExcelJob(j)) j,
  ];
  final out = <JobTwin>[];
  for (final p in jobs) {
    if (!isPastedJob(p) || p.lines.isNotEmpty || p.parts.isNotEmpty) {
      continue;
    }
    final notSame = {for (final x in (p.data['notSame'] as List?) ?? []) '$x'};
    final c = <(Job, int, int)>[];
    for (final e in excel) {
      if (notSame.contains(e.id)) continue;
      final g = dayGap(p.tarih, e.tarih);
      if (g == null || g > 1) continue;
      c.add((e, g, sharedWords(p, e)));
    }
    if (c.isEmpty) continue;
    c.sort((a, b) {
      final w = b.$3.compareTo(a.$3);
      return w != 0 ? w : a.$2.compareTo(b.$2);
    });
    out.add(JobTwin(p, [for (final x in c) x.$1]));
  }
  out.sort((a, b) => b.pasted.tarih.compareTo(a.pasted.tarih));
  return out;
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
