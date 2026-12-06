// Reads a build sheet pasted as a table: from a doc, a spreadsheet or a
// chat. Markdown pipe tables and tab-separated rows both work; a heading
// line above a table names the unit its rows belong to.

/// Rows ready to save as BuildItems (without 'ord').
List<Map<String, dynamic>> parseBuildTable(String text, {String unit = ''}) {
  final out = <Map<String, dynamic>>[];
  var cur = unit;
  Map<String, int>? cols;
  var skip = false; // inside a table that is not a build sheet

  List<String>? cells(String line) {
    final l = line.trim();
    if (l.contains('\t')) return l.split('\t').map((c) => c.trim()).toList();
    if (!l.startsWith('|')) return null;
    var s = l.substring(1);
    if (s.endsWith('|')) s = s.substring(0, s.length - 1);
    return s.split('|').map((c) => c.trim()).toList();
  }

  for (final raw in text.split(RegExp(r'\r?\n'))) {
    final line = raw.trim();
    if (line.isEmpty) {
      continue;
    }
    final c = cells(line);
    if (c == null) {
      // A heading or a plain line above a table: the unit of what follows.
      final h = line.replaceFirst(RegExp(r'^#+\s*'), '').trim();
      if (h.isNotEmpty && h.length < 80) cur = h;
      cols = null;
      skip = false;
      continue;
    }
    if (c.every((x) => RegExp(r'^:?-{2,}:?$').hasMatch(x) || x.isEmpty)) {
      continue; // the |---|---| line
    }
    if (skip) continue;
    if (cols == null) {
      // Decisions, work done, plans, schedules, shopping lists and sources
      // are not build sheet rows: skip those tables whole.
      if (_otherTable(c)) {
        skip = true;
        continue;
      }
      final h = _header(c);
      if (h != null) {
        cols = h;
        continue;
      }
      if (c.length > 3) {
        skip = true; // a table we don't understand
        continue;
      }
      cols = {'name': 0, if (c.length > 1) 'number': 1};
    }
    String at(String k) {
      final i = cols![k];
      return i == null || i >= c.length ? '' : c[i];
    }

    final name = at('name');
    if (name.isEmpty) continue;
    final originText = at('origin');
    final number = at('number');
    final note = [
      at('note'),
      if (_origin(originText) == 'Not known' &&
          !RegExp(r'^(not known|unknown|\?)?$')
              .hasMatch(originText.toLowerCase()))
        originText,
    ].where((s) => s.isNotEmpty).join(' · ');
    out.add({
      'unit': at('unit').isNotEmpty ? at('unit') : cur,
      'name': name,
      'number': number == '?' ? '' : number,
      'origin': _origin(originText),
      'confidence': _confidence(at('confidence')),
      'place': _place('${at('place')} $originText'),
      'note': note,
      'photoRefs': at('photos'),
      'src': 'paste',
    });
  }
  return out;
}

bool _otherTable(List<String> c) {
  final h = c.join(' | ').toLowerCase();
  return RegExp(
    r'\bdate\b|decision|interval|last done|must do|wishlist|bought for|'
    r'\bjob\b|source|reason for|tarih|karar|identification|discussed|'
    r'\breference\b',
  ).hasMatch(h);
}

Map<String, int>? _header(List<String> c) {
  final m = <String, int>{};
  for (var i = 0; i < c.length; i++) {
    final h = c[i].toLowerCase();
    String? k;
    if (RegExp(r'show|what|desc|açıklama').hasMatch(h)) {
      k = 'note';
    } else if (RegExp(r'photo|foto').hasMatch(h)) {
      k = 'photos';
    } else if (RegExp(r'confiden|sure|emin').hasMatch(h)) {
      k = 'confidence';
    } else if (RegExp(r'original|origin|changed|orijinal').hasMatch(h)) {
      k = 'origin';
    } else if (RegExp(r'number|casting|part no|numara|kod').hasMatch(h)) {
      k = 'number';
    } else if (RegExp(r'status|place|where|durum').hasMatch(h)) {
      k = 'place';
    } else if (RegExp(r'^unit$|^group$|ünite').hasMatch(h)) {
      k = 'unit';
    } else if (RegExp(r'component|item|part|parça|kalem|name').hasMatch(h)) {
      k = 'name';
    } else if (RegExp(r'^notes?$|^not$').hasMatch(h)) {
      k = 'note';
    }
    if (k != null) m.putIfAbsent(k, () => i);
  }
  return m.containsKey('name') && m.length >= 2 ? m : null;
}

String _origin(String t) {
  final s = t.toLowerCase();
  if (s.isEmpty) return 'Not known';
  if (RegExp(r'refresh|refinish|restor').hasMatch(s)) {
    return 'Original, refinished';
  }
  if (s.contains('aftermarket')) return 'Aftermarket';
  if (s.contains('upgrade')) return 'Upgrade';
  if (RegExp(r'not original|replace|changed|swapped|spare').hasMatch(s)) {
    return 'Replacement';
  }
  if (s.startsWith('original')) return 'Original';
  return 'Not known';
}

String _confidence(String t) {
  final s = t.toLowerCase();
  if (s.contains('hypothes') || s.contains('guess')) return 'Hypothesis';
  if (s.contains('confirm')) return 'Confirmed';
  return 'Unknown';
}

String _place(String t) {
  final s = t.toLowerCase();
  if (s.contains('spare') || s.contains('fallback')) return 'Spare';
  if (RegExp(r'off the car|removed|planned').hasMatch(s)) return 'Off the car';
  return 'Fitted';
}
