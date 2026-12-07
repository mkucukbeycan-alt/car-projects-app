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
    final status = placeFromText(at('place'), originText);
    final note = [
      at('note'),
      if (!status.clear) 'Status as pasted: "${at('place').trim()}"',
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
      'place': status.place,
      if (status.fate.isNotEmpty) 'fate': status.fate,
      if (!status.clear) unclearKey: true,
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

/// Marks a pasted row whose status text was not understood. Shown in the
/// paste preview, never saved (see [forSaving]).
const unclearKey = '_placeUnclear';

/// Drops preview-only keys before a pasted row is saved.
Map<String, dynamic> forSaving(Map<String, dynamic> r) => {
  for (final e in r.entries)
    if (!e.key.startsWith('_')) e.key: e.value,
};

/// Installation status from a pasted status column (and, when that is
/// empty, the origin column). Audit ARC-01: every status is recognised,
/// negations first, English and Turkish. Text it cannot read is set to
/// Fitted, as before, but reported as unclear ([clear] false) so the paste
/// preview asks you to check it. An empty status means Fitted (a build
/// sheet lists what is on the car).
({String place, String fate, bool clear}) placeFromText(
  String status, [
  String origin = '',
]) {
  ({String place, String fate, bool clear}) r(String p, [String f = '']) =>
      (place: p, fate: f, clear: true);
  final s = status.toLowerCase().trim();
  final o = origin.toLowerCase();
  bool has(String re) => RegExp(re).hasMatch(s);
  // Bought or kept, not on the car yet ("not fitted yet" is this, not
  // absent).
  if (has(
    r'waiting|to be fitted|fitted yet|installed yet|takılacak|'
    r'takilacak',
  )) {
    return r('Off the car', 'Waiting to be fitted');
  }
  // The car does not have it.
  if (has(
    r'not fitted|not installed|not equipped|never fitted|absent|'
    r'deleted|not present|takılı değil|takili degil|yok\b',
  )) {
    return r('Not fitted');
  }
  if (has(r'spare|fallback|yedek')) return r('Off the car', 'Keep as spare');
  if (has(r'for sale|satılık|satilik')) return r('Off the car', 'For sale');
  if (has(r'\bsold\b|satıldı|satildi')) return r('Off the car', 'Sold');
  if (has(r'off the car|removed|sökük|sokuk|söküldü|sokuldu|çıkarıldı')) {
    return r('Off the car');
  }
  if (has(r'order|sipariş|siparis')) return r('Ordered');
  if (has(r'plan|planlan')) return r('Planned');
  if (has(r'fitted|installed|on the car|in the car|takılı|takili|mevcut')) {
    return r('Fitted');
  }
  if (s.isEmpty || RegExp(r'^(\?|—|-|n/?a)$').hasMatch(s)) {
    // No status given: the origin column may still say spare (older
    // records put "kept as fallback" there).
    if (RegExp(r'spare|fallback').hasMatch(o)) {
      return r('Off the car', 'Keep as spare');
    }
    return r('Fitted');
  }
  return (place: 'Fitted', fate: '', clear: false);
}
