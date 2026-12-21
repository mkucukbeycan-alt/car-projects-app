// Editing helpers shared by the editor, the sale dialog and rate import.
// Same rules as the web app, so data written here matches what it wrote.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Result of reading a price field: a number, an optional formula text
/// ("=27*0.71", kept like the Excel), or an error.
class Amount {
  final double? v;
  final String? f;
  final bool err;
  const Amount(this.v, this.f, {this.err = false});
  static const bad = Amount(null, null, err: true);
}

/// Reads "4500", "27,5", "=27*0.71" or "(12+3)*1,1". Commas are decimals.
Amount parseAmt(String input) {
  var s = input.trim();
  if (s.startsWith('=')) s = s.substring(1);
  if (s.isEmpty) return const Amount(null, null);
  final e = s.replaceAll(',', '.').replaceAll(RegExp(r'\s'), '');
  if (!RegExp(r'^[-+*/().0-9]+$').hasMatch(e)) return Amount.bad;
  final p = _Expr(e);
  double v;
  try {
    v = p.parse();
  } catch (_) {
    return Amount.bad;
  }
  if (!v.isFinite) return Amount.bad;
  final isFormula = RegExp(r'[*/+]|.-').hasMatch(e);
  return Amount((v * 1e4).round() / 1e4, isFormula ? '=$e' : null);
}

class _Expr {
  final String s;
  int i = 0;
  _Expr(this.s);

  double parse() {
    final v = _sum();
    if (i != s.length) throw const FormatException();
    return v;
  }

  double _sum() {
    var v = _prod();
    while (i < s.length && (s[i] == '+' || s[i] == '-')) {
      final op = s[i++];
      final r = _prod();
      v = op == '+' ? v + r : v - r;
    }
    return v;
  }

  double _prod() {
    var v = _unary();
    while (i < s.length && (s[i] == '*' || s[i] == '/')) {
      final op = s[i++];
      final r = _unary();
      v = op == '*' ? v * r : v / r;
    }
    return v;
  }

  double _unary() {
    if (i < s.length && s[i] == '-') {
      i++;
      return -_unary();
    }
    if (i < s.length && s[i] == '+') {
      i++;
      return _unary();
    }
    if (i < s.length && s[i] == '(') {
      i++;
      final v = _sum();
      if (i >= s.length || s[i] != ')') throw const FormatException();
      i++;
      return v;
    }
    final m = RegExp(r'\d+(\.\d+)?|\.\d+').matchAsPrefix(s, i);
    if (m == null) throw const FormatException();
    i = m.end;
    return double.parse(m.group(0)!);
  }
}

/// Text shown in the price box for an existing amount.
String amountText(num? tutar, String tutarF) {
  if (tutarF.startsWith('=')) return tutarF.substring(1);
  if (tutar == null) return '';
  return tutar % 1 == 0 ? tutar.toInt().toString() : tutar.toString();
}

/// Drops empty values, like the web app's clean().
Map<String, dynamic> clean(Map<String, dynamic> m) => {
  for (final e in m.entries)
    if (e.key != 'id' &&
        e.key != 'deleting' && // a protected deletion's mark (protect.dart)
        e.value != null &&
        !(e.value is String && (e.value as String).trim().isEmpty))
      e.key: e.value is String ? (e.value as String).trim() : e.value,
};

// ---------------- exchange-rate files ----------------

/// "02.12.2026", "2-12-2026", "2026-12-02", or an Excel day number.
String? parseDate(Object? v) {
  if (v == null) return null;
  if (v is num) {
    final d = DateTime.utc(1899, 12, 30).add(Duration(days: v.round()));
    return _ymd(d);
  }
  final t = '$v'.trim();
  var m = RegExp(r'^(\d{1,2})[-./](\d{1,2})[-./](\d{4})').firstMatch(t);
  if (m != null) {
    return '${m[3]}-${m[2]!.padLeft(2, '0')}-${m[1]!.padLeft(2, '0')}';
  }
  m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(t);
  if (m != null) return m[0];
  final n = num.tryParse(t);
  if (n != null && n > 20000 && n < 80000) return parseDate(n);
  return null;
}

String _ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

double parseNum(Object? v) {
  if (v is num) return v.toDouble();
  final t = '${v ?? ''}'.trim();
  if (t.isEmpty) return double.nan;
  final s = t.contains(',') && !t.contains('.')
      ? t.replaceAll(',', '.')
      : t.replaceAll(',', '');
  return double.tryParse(s) ?? double.nan;
}

/// Reads a TCMB daily XML (today.xml) or an EVDS .xlsx export.
/// Returns rows of (date, USD efektif alış, EUR efektif alış).
List<(String, double, double)> parseRateFile(String name, Uint8List bytes) {
  final n = name.toLowerCase();
  if (n.endsWith('.xml') ||
      (bytes.length > 5 &&
          utf8.decode(bytes.sublist(0, 5), allowMalformed: true) == '<?xml')) {
    return _parseTcmbXml(utf8.decode(bytes, allowMalformed: true));
  }
  return _parseXlsx(bytes);
}

List<(String, double, double)> _parseTcmbXml(String xml) {
  final root = RegExp(r'<Tarih_Date[^>]*>').firstMatch(xml);
  if (root == null) {
    throw const FormatException('This XML is not a TCMB rates file.');
  }
  String? attr(String tag, String a) =>
      RegExp('$a="([^"]*)"').firstMatch(tag)?.group(1);
  final d =
      parseDate(attr(root[0]!, 'Tarih')) ?? parseDate(attr(root[0]!, 'Date'));
  double rate(String code) {
    final m = RegExp(
      '<Currency[^>]*(?:Kod|CurrencyCode)="$code"[^>]*>([\\s\\S]*?)</Currency>',
    ).firstMatch(xml);
    final b = m == null
        ? null
        : RegExp(r'<BanknoteBuying>([^<]*)</BanknoteBuying>').firstMatch(m[1]!);
    return b == null ? double.nan : parseNum(b[1]);
  }

  final u = rate('USD'), e = rate('EUR');
  if (d == null || !(u > 0) || !(e > 0)) {
    throw const FormatException(
      'No USD and EUR efektif alış rates in this file.',
    );
  }
  return [(d, u, e)];
}

List<(String, double, double)> _parseXlsx(Uint8List bytes) {
  final Archive zip;
  try {
    zip = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw const FormatException(
      'Choose a TCMB .xml file or an EVDS .xlsx file.',
    );
  }
  String? text(String path) {
    final f = zip.findFile(path);
    return f == null ? null : utf8.decode(f.readBytes()!, allowMalformed: true);
  }

  String unesc(String s) => s
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&');

  final shared = <String>[
    for (final si in RegExp(
      r'<si>([\s\S]*?)</si>',
    ).allMatches(text('xl/sharedStrings.xml') ?? ''))
      unesc(
        RegExp(r'<t[^>]*>([^<]*)</t>')
            .allMatches(si[1]!)
            .map((m) => m[1]!)
            .join(),
      ),
  ];
  int col(String ref) {
    var c = 0;
    for (final ch in RegExp(r'^[A-Z]+').firstMatch(ref)![0]!.codeUnits) {
      c = c * 26 + ch - 64;
    }
    return c - 1;
  }

  final sheets =
      zip.files
          .where(
            (f) => RegExp(r'^xl/worksheets/sheet\d+\.xml$').hasMatch(f.name),
          )
          .toList()
        ..sort((a, b) => a.name.compareTo(b.name));
  for (final sf in sheets) {
    final xml = utf8.decode(sf.readBytes()!, allowMalformed: true);
    final rows = <List<Object?>>[];
    for (final rm in RegExp(r'<row[^>]*>([\s\S]*?)</row>').allMatches(xml)) {
      final row = <Object?>[];
      for (final cm in RegExp(
        r'<c ([^>]*?)(?:/>|>([\s\S]*?)</c>)',
      ).allMatches(rm[1]!)) {
        final attrs = cm[1]!;
        final ref = RegExp(r'r="([A-Z]+)\d+"').firstMatch(attrs)?.group(1);
        if (ref == null) continue;
        final t = RegExp(r't="(\w+)"').firstMatch(attrs)?.group(1);
        final body = cm[2] ?? '';
        final v = RegExp(r'<v>([^<]*)</v>').firstMatch(body)?.group(1);
        Object? val;
        if (t == 's' && v != null) {
          val = shared[int.parse(v)];
        } else if (t == 'inlineStr') {
          val = unesc(
            RegExp(r'<t[^>]*>([^<]*)</t>')
                .allMatches(body)
                .map((m) => m[1]!)
                .join(),
          );
        } else if (t == 'str') {
          val = v == null ? null : unesc(v);
        } else {
          val = v == null ? null : num.tryParse(v);
        }
        final c = col(ref);
        while (row.length <= c) {
          row.add(null);
        }
        row[c] = val;
      }
      rows.add(row);
    }
    final out = <(String, double, double)>[];
    for (var h = 0; h < rows.length && h < 30; h++) {
      final hd = rows[h]
          .map(
            (x) => '${x ?? ''}'.toUpperCase().replaceAll(RegExp(r'[^A-Z]'), ''),
          )
          .toList();
      final iu = hd.indexWhere((x) => x.contains('USDAEF')),
          ie = hd.indexWhere((x) => x.contains('EURAEF'));
      if (iu < 0 || ie < 0) continue;
      for (final r in rows.skip(h + 1)) {
        if (r.isEmpty) continue;
        final d = parseDate(r[0]);
        final u = iu < r.length ? parseNum(r[iu]) : double.nan;
        final e = ie < r.length ? parseNum(r[ie]) : double.nan;
        if (d != null && u > 0 && e > 0) out.add((d, u, e));
      }
      if (out.isNotEmpty) return out;
    }
  }
  throw const FormatException(
    'No USD and EUR efektif alış columns found in this file.',
  );
}

/// Fields a record keeps that its editor does not show: where an import
/// came from and its re-import keys (Phase 2), and the inventory flag
/// (Phase 3). Editors save whole documents, so they carry these over.
const keptFields = [
  'src',
  'srcKey',
  'fp',
  'xl',
  'inv',
  'no',
  'row',
  'maint',
  'job',
  'reviewed',
  'doneMoved',
  // work packages and the duplicate review (ADR-10)
  'parent',
  'distinct',
  'also',
  'mergedInto',
  'merged',
  'prevStatus',
  'keepBefore',
  'keepAfter',
  'project',
  'effort',
  // Stage 2 (DB-1, DB-3): kept by editors that don't show them
  'need',
  'when',
  'whenKind',
  'due',
  'visit',
  // R3: which Work done records use a cost, and the conflict counter
  'alloc',
  'allocRev',
  // Stage 3 (DB-2, R4, R5): parts needed, blockers, parts in Work done,
  // part history
  'needs',
  'waitFor',
  'sequential',
  'partsNone',
  'parts',
  'history',
  // Same job twice (v0.29.2): where a pasted job came from, the pasted
  // records merged into an Excel job, pairs marked not the same
  'from',
  'mergedFrom',
  'notSame',
  // The wishlist item a Work done was recorded from or put under.
  'wish',
];

/// [data] with the [keptFields] of [old] that it does not set itself.
Map<String, dynamic> carryOver(
  Map<String, dynamic>? old,
  Map<String, dynamic> data,
) => {
  if (old != null)
    for (final f in keptFields)
      if (old[f] != null && data[f] == null) f: old[f],
  for (final e in data.entries)
    if (e.value != null || old?[e.key] == null) e.key: e.value,
};
