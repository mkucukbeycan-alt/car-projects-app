// A car's notebook as plain text (markdown), to copy into a chat, an email
// or a document.
import 'models.dart';

String notebookText(Car car, List<NoteEntry> notes, {required String today}) {
  final b = StringBuffer('# ${car.title} — notebook\n\nExported $today.\n');
  String line(NoteEntry n) {
    final head = [
      if (n.tarih.isNotEmpty) n.tarih,
      if (n.group.isNotEmpty) n.group,
    ].join(' · ');
    final extra = [
      if (n.why.isNotEmpty) 'Why: ${n.why}',
      if (n.alt.isNotEmpty) 'Rejected: ${n.alt}',
      if (n.outcome.isNotEmpty) 'Outcome: ${n.outcome}',
      if (n.confidence == 'Hypothesis') 'Not confirmed',
      if (n.from.isNotEmpty && n.from != 'app') 'From ${n.from}',
    ];
    return '- ${head.isEmpty ? '' : '$head: '}${n.title}'
        '${extra.isEmpty ? '' : '\n  ${extra.join('. ')}'}';
  }

  void section(String title, Iterable<NoteEntry> l) {
    final x = l.toList();
    if (x.isEmpty) return;
    b.write('\n## $title (${x.length})\n\n');
    for (final n in x) {
      b.writeln(line(n));
    }
  }

  section('Open', notes.where((n) => n.open));
  final settled = notes.where((n) => !n.open && !n.rejected);
  section('Rejected ideas', notes.where((n) => n.rejected));
  section('Decisions', settled.where((n) => n.kind == 'Decision'));
  section('Diagnostics', settled.where((n) => n.kind == 'Diagnostic'));
  section('Answered questions', settled.where((n) => n.kind == 'Question'));
  section('Notes', settled.where((n) => n.kind == 'Note'));
  section('History of changes', settled.where((n) => n.kind == 'Change'));
  return b.toString();
}
