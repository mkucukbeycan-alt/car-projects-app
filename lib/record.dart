// Reads a whole vehicle record pasted from a chat (the prompt asks ChatGPT
// or Gemini for build sheet, decisions, work done, wishlist, maintenance,
// spares, open questions and sources) and sorts each part to its place in
// the app. Tables can be tab-separated or markdown pipes.
import 'hdate.dart';
import 'build.dart';

class RecordImport {
  final List<Map<String, dynamic>> build;
  final List<Map<String, dynamic>> notes; // decisions, diagnostics, questions
  final List<Map<String, dynamic>> wish;
  final List<Map<String, dynamic>> jobs;
  final List<Map<String, dynamic>> spares; // only parts on the shelf
  final int otherParts; // spare-part rows not on the shelf, left out

  RecordImport({
    required this.build,
    required this.notes,
    required this.wish,
    required this.jobs,
    required this.spares,
    this.otherParts = 0,
  });

  bool get isEmpty =>
      build.isEmpty &&
      notes.isEmpty &&
      wish.isEmpty &&
      jobs.isEmpty &&
      spares.isEmpty;

  RecordImport copyWith({
    List<Map<String, dynamic>>? build,
    List<Map<String, dynamic>>? notes,
    List<Map<String, dynamic>>? wish,
    List<Map<String, dynamic>>? jobs,
    List<Map<String, dynamic>>? spares,
  }) => RecordImport(
    build: build ?? this.build,
    notes: notes ?? this.notes,
    wish: wish ?? this.wish,
    jobs: jobs ?? this.jobs,
    spares: spares ?? this.spares,
    otherParts: otherParts,
  );
}

List<String>? _cells(String line) {
  final l = line.trim();
  if (l.contains('\t')) return l.split('\t').map((c) => c.trim()).toList();
  if (!l.startsWith('|')) return null;
  var s = l.substring(1);
  if (s.endsWith('|')) s = s.substring(0, s.length - 1);
  return s.split('|').map((c) => c.trim()).toList();
}

bool _rule(List<String> c) =>
    c.every((x) => RegExp(r'^:?-{2,}:?$').hasMatch(x) || x.isEmpty);

String _plain(String s) => s.replaceAll(RegExp(r'\*\*|__|`'), '').trim();

/// '?' and other placeholders become empty.
String _v(String s) {
  final t = _plain(s);
  return RegExp(
        r'^(\?|—|-|n/?a|unknown|not known)$',
        caseSensitive: false,
      ).hasMatch(t)
      ? ''
      : t;
}

/// As exact as the record says: a day, a month or only a year
/// (see hdate.dart); anything else is empty.
String _date(String s) => parseHistDate(s);

String _conf(String s) {
  final t = s.toLowerCase();
  if (t.contains('hypothes')) return 'Hypothesis';
  if (t.contains('confirm')) return 'Confirmed';
  return 'Unknown';
}

class _Table {
  final String section; // the numbered section it is in, e.g. "2. Decisions"
  final List<String> head;
  final rows = <List<String>>[];
  _Table(this.section, this.head);

  int? col(String pattern) {
    final re = RegExp(pattern, caseSensitive: false);
    for (var i = 0; i < head.length; i++) {
      if (re.hasMatch(head[i])) return i;
    }
    return null;
  }

  String at(List<String> r, int? i) =>
      i == null || i >= r.length ? '' : _v(r[i]);
}

RecordImport parseRecord(String text) {
  final tables = <_Table>[];
  final questions = <Map<String, dynamic>>[];
  var section = '';
  var group = '';
  _Table? cur;
  for (final raw in text.split(RegExp(r'\r?\n'))) {
    final line = raw.trim();
    if (line.isEmpty) {
      cur = null;
      continue;
    }
    final c = _cells(line);
    if (c == null) {
      cur = null;
      final h = line.replaceFirst(RegExp(r'^#+\s*'), '');
      if (RegExp(r'^\d+\.\s+\S').hasMatch(h)) {
        section = h;
        group = '';
        continue;
      }
      final bullet = RegExp(r'^[-*•]\s+(.*)$').firstMatch(h);
      if (bullet != null &&
          RegExp(r'open question', caseSensitive: false).hasMatch(section)) {
        final q = _question(bullet.group(1)!, group);
        if (q != null) questions.add(q);
      } else if (bullet == null && h.length < 80) {
        group = _plain(h).replaceAll(RegExp(r':$'), '');
      }
      continue;
    }
    if (_rule(c)) continue;
    if (cur == null) {
      cur = _Table(section, c);
      tables.add(cur);
    } else {
      cur.rows.add(c);
    }
  }

  final notes = <Map<String, dynamic>>[];
  final wish = <Map<String, dynamic>>[];
  final jobs = <Map<String, dynamic>>[];
  final spares = <Map<String, dynamic>>[];
  var other = 0;

  for (final t in tables) {
    final h = t.head.join(' | ').toLowerCase();
    if (h.contains('decision')) {
      final cd = t.col(r'date'), cx = t.col(r'decision');
      final cw = t.col(r'why|reason'), ca = t.col(r'alternative|rejected');
      for (final r in t.rows) {
        final title = t.at(r, cx);
        if (title.isEmpty) continue;
        notes.add({
          'kind': 'Decision',
          'tarih': _date(t.at(r, cd)),
          'title': title,
          'why': t.at(r, cw),
          'alt': t.at(r, ca),
          'confidence': _conf(title),
          'status':
              RegExp(
                r'hypothes|plan\b|future|deferred|consider',
                caseSensitive: false,
              ).hasMatch(title)
              ? 'Open'
              : 'Settled',
        });
      }
    } else if (h.contains('observation')) {
      final cd = t.col(r'date'), cs = t.col(r'system|area');
      final co = t.col(r'observation'), cc = t.col(r'confiden');
      final cu = t.col(r'outcome|result');
      for (final r in t.rows) {
        final title = t.at(r, co);
        if (title.isEmpty) continue;
        final outcome = t.at(r, cu);
        notes.add({
          'kind': 'Diagnostic',
          'tarih': _date(t.at(r, cd)),
          'title': title,
          'group': t.at(r, cs),
          'outcome': outcome,
          'confidence': _conf(t.at(r, cc)),
          'status':
              RegExp(
                r'unresolved|pending|not established|uncertain|not conclusive|'
                r'not recovered|open',
                caseSensitive: false,
              ).hasMatch(outcome)
              ? 'Open'
              : 'Settled',
        });
      }
    } else if (RegExp(r'must do|nice to have|wishlist').hasMatch(h)) {
      final ci = t.col(r'^item|what|job|^part$'), cm = t.col(r'must|nice');
      final cw = t.col(r'why|reason'), cp = t.col(r'parts');
      final cn = t.col(r'^notes?$');
      for (final r in t.rows) {
        final title = t.at(r, ci ?? 0);
        if (title.isEmpty) continue;
        final must = t.at(r, cm);
        wish.add({
          'title': title,
          'must': must.toLowerCase().startsWith('must'),
          'why': t.at(r, cw),
          'parts': t.at(r, cp),
          'note': [
            if (must.contains('—') || must.toLowerCase().contains(' if ')) must,
            t.at(r, cn),
          ].where((x) => x.isNotEmpty).join(' · '),
        });
      }
    } else if (h.contains('job') && h.contains('date')) {
      final cd = t.col(r'date'), ck = t.col(r'^km|mileage|odometer');
      final cj = t.col(r'job'), ct = t.col(r'type');
      final cw = t.col(r'who'), cn = t.col(r'notes?');
      for (final r in t.rows) {
        final title = t.at(r, cj);
        if (title.isEmpty) continue;
        final km = t.at(r, ck), who = t.at(r, cw);
        jobs.add({
          'tarih': _date(t.at(r, cd)),
          'title': title,
          'type': t.at(r, ct).toLowerCase().startsWith('maint')
              ? 'maintenance'
              : 'restoration',
          'lines': <Map<String, dynamic>>[],
          'note': [
            t.at(r, cn),
            if (who.isNotEmpty) 'Done by: $who',
            if (km.isNotEmpty) 'Km: $km',
          ].where((x) => x.isNotEmpty).join('\n'),
        });
      }
    } else if (h.contains('bought for')) {
      final cp = t.col(r'^part|item|name'), cn = t.col(r'number|part no');
      final cb = t.col(r'bought for'), cs = t.col(r'status');
      final co = t.col(r'^notes?$');
      for (final r in t.rows) {
        final name = t.at(r, cp ?? 0);
        if (name.isEmpty) continue;
        final status = t.at(r, cs).toLowerCase();
        if (!RegExp(r'on (the )?shelf|in stock|on hand').hasMatch(status)) {
          other++;
          continue;
        }
        spares.add({
          'name': name,
          'partNo': t.at(r, cn),
          'status': 'In stock',
          'note': [
            if (t.at(r, cb).isNotEmpty) 'For: ${t.at(r, cb)}',
            t.at(r, co),
          ].where((x) => x.isNotEmpty).join(' · '),
        });
      }
    }
  }
  notes.addAll(questions);
  return RecordImport(
    build: parseBuildTable(text),
    notes: notes,
    wish: wish,
    jobs: jobs,
    spares: spares,
    otherParts: other,
  );
}

/// "- Unknown: exact engine number" → an open question in [group].
Map<String, dynamic>? _question(String line, String group) {
  final t = _plain(line);
  if (t.isEmpty) return null;
  final m = RegExp(r'^([^:]{3,40}):\s*(.+)$').firstMatch(t);
  final lead = m?.group(1)?.toLowerCase() ?? '';
  final body = m == null ? t : m.group(2)!;
  final resolved = lead.startsWith('confirmed') && !lead.contains('unresolved');
  return {
    'kind': 'Question',
    'title': body,
    'group': group,
    'confidence': lead.contains('hypothes')
        ? 'Hypothesis'
        : lead.startsWith('confirmed')
        ? 'Confirmed'
        : 'Unknown',
    'status': resolved ? 'Settled' : 'Open',
    if (lead.contains('symptom')) 'outcome': 'Unresolved symptom',
  };
}

/// Leaves out what the car already has: the same note, wish, job title on
/// the same date, or part. Jobs dated on a day that already has a job from
/// the workbook, or a day either side of it (v0.29.2), are left out too:
/// the workbook is the record of what was bought and done.
RecordImport withoutKnown(
  RecordImport r, {
  required Iterable<(String, String)> notes, // (kind, title)
  required Iterable<String> wish,
  required Iterable<(String, String, bool)> jobs, // (date, title, from xlsx)
  required Iterable<String> parts,
  required Iterable<String> build, // unit|name
}) {
  String k(Object? s) =>
      '$s'.toLowerCase().replaceAll(RegExp(r'[^a-z0-9çğıöşü]+'), '');
  final n = {for (final x in notes) '${x.$1}|${k(x.$2)}'};
  final w = {for (final x in wish) k(x)};
  final j = {for (final x in jobs) '${x.$1}|${k(x.$2)}'};
  final xlsxDays = {
    for (final x in jobs)
      if (x.$3 && x.$1.length == 10) x.$1,
  };
  final p = {for (final x in parts) k(x)};
  final b = {for (final x in build) k(x)};
  return r.copyWith(
    build: [
      for (final x in r.build)
        if (!b.contains(k('${x['unit']}|${x['name']}'))) x,
    ],
    notes: [
      for (final x in r.notes)
        if (!n.contains('${x['kind']}|${k(x['title'])}')) x,
    ],
    wish: [
      for (final x in r.wish)
        if (!w.contains(k(x['title']))) x,
    ],
    jobs: [
      for (final x in r.jobs)
        if (!j.contains('${x['tarih']}|${k(x['title'])}') &&
            !xlsxDays.any((d) => (dayGap(d, '${x['tarih']}') ?? 2) <= 1))
          x,
    ],
    spares: [
      for (final x in r.spares)
        if (!p.contains(k('${x['name']}${x['partNo']}'))) x,
    ],
  );
}
