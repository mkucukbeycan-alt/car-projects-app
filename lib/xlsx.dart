// Minimal .xlsx reader: sheet names, and for every cell both the value Excel
// saved last and the formula text, if any. Formulas are not recalculated; the
// saved value is what Excel showed when the file was last saved.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

class XCell {
  final Object? v; // num, String, or null
  final String? f; // formula without the leading "="
  final String fill; // solid fill: 'theme:9', 'rgb:FF92D050' or ''
  const XCell(this.v, this.f, [this.fill = '']);
  num? get n => v is num ? v as num : null;
  String get s => v == null ? '' : '$v'.trim();
}

class XSheet {
  final String name;
  final Map<String, XCell> cells; // "B12" -> cell
  XSheet(this.name, this.cells);

  XCell? at(String col, int row) => cells['$col$row'];
  Object? v(String col, int row) => cells['$col$row']?.v;

  int get maxRow {
    var m = 0;
    for (final k in cells.keys) {
      final r = int.parse(k.replaceAll(RegExp(r'[A-Z]'), ''));
      if (r > m) m = r;
    }
    return m;
  }

  /// Column letters used anywhere in [row], in order.
  List<String> colsIn(int row) {
    final out = <String>[];
    for (final k in cells.keys) {
      final m = RegExp(r'^([A-Z]+)(\d+)$').firstMatch(k)!;
      if (int.parse(m[2]!) == row) out.add(m[1]!);
    }
    out.sort((a, b) => colIndex(a).compareTo(colIndex(b)));
    return out;
  }
}

int colIndex(String letters) {
  var c = 0;
  for (final ch in letters.codeUnits) {
    c = c * 26 + ch - 64;
  }
  return c - 1;
}

String colName(int index) {
  var n = index + 1, s = '';
  while (n > 0) {
    final r = (n - 1) % 26;
    s = String.fromCharCode(65 + r) + s;
    n = (n - 1) ~/ 26;
  }
  return s;
}

String _unesc(String s) => s
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAllMapped(
      RegExp(r'&#(\d+);'),
      (m) => String.fromCharCode(int.parse(m[1]!)),
    )
    .replaceAll('&amp;', '&');

/// Reads every worksheet. Throws [FormatException] if this is not an .xlsx.
List<XSheet> readXlsx(Uint8List bytes) {
  final Archive zip;
  try {
    zip = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw const FormatException('This is not an Excel .xlsx file.');
  }
  String? text(String path) {
    final f = zip.findFile(path);
    return f == null ? null : utf8.decode(f.readBytes()!, allowMalformed: true);
  }

  final wb = text('xl/workbook.xml');
  if (wb == null) {
    throw const FormatException('This is not an Excel .xlsx file.');
  }
  final rels = text('xl/_rels/workbook.xml.rels') ?? '';
  final target = <String, String>{};
  for (final m in RegExp(r'<Relationship\b([^>]*)/?>').allMatches(rels)) {
    final id = RegExp(r'Id="([^"]*)"').firstMatch(m[1]!)?.group(1);
    final t = RegExp(r'Target="([^"]*)"').firstMatch(m[1]!)?.group(1);
    if (id != null && t != null) {
      target[id] = t.startsWith('/') ? t.substring(1) : 'xl/$t';
    }
  }

  final shared = <String>[
    for (final si in RegExp(
      r'<si>([\s\S]*?)</si>',
    ).allMatches(text('xl/sharedStrings.xml') ?? ''))
      _unesc(
        RegExp(r'<t[^>]*>([^<]*)</t>')
            .allMatches(si[1]!)
            .map((m) => m[1]!)
            .join(),
      ),
  ];

  final fills = _fills(text('xl/styles.xml') ?? '');

  final out = <XSheet>[];
  for (final m in RegExp(r'<sheet\b([^>]*)/>').allMatches(wb)) {
    final a = m[1]!;
    final name = _unesc(
      RegExp(r'name="([^"]*)"').firstMatch(a)?.group(1) ?? '',
    );
    final rid = RegExp(r'r:id="([^"]*)"').firstMatch(a)?.group(1);
    final path = rid == null ? null : target[rid];
    final xml = path == null ? null : text(path);
    if (xml == null) continue;
    final cells = <String, XCell>{};
    for (final cm in RegExp(
      r'<c ([^>]*?)(?:/>|>([\s\S]*?)</c>)',
    ).allMatches(xml)) {
      final attrs = cm[1]!;
      final ref = RegExp(r'r="([A-Z]+\d+)"').firstMatch(attrs)?.group(1);
      if (ref == null) continue;
      final t = RegExp(r'\bt="(\w+)"').firstMatch(attrs)?.group(1);
      final body = cm[2] ?? '';
      final v = RegExp(r'<v>([^<]*)</v>').firstMatch(body)?.group(1);
      final fm = RegExp(r'<f[^>]*>([^<]*)</f>').firstMatch(body);
      final f = fm == null ? null : _unesc(fm[1]!);
      Object? val;
      if (t == 's' && v != null) {
        val = shared[int.parse(v)];
      } else if (t == 'inlineStr') {
        val = _unesc(
          RegExp(r'<t[^>]*>([^<]*)</t>')
              .allMatches(body)
              .map((m) => m[1]!)
              .join(),
        );
      } else if (t == 'str' || t == 'e') {
        val = v == null ? null : _unesc(v);
      } else if (t == 'b') {
        val = v == '1';
      } else {
        val = v == null ? null : num.tryParse(v);
      }
      final st = int.tryParse(
        RegExp(r'\bs="(\d+)"').firstMatch(attrs)?.group(1) ?? '',
      );
      final fill = st != null && st < fills.length ? fills[st] : '';
      if (val == null && (f == null || f.isEmpty) && fill.isEmpty) continue;
      cells[ref] = XCell(val, f == null || f.isEmpty ? null : f, fill);
    }
    out.add(XSheet(name, cells));
  }
  return out;
}

/// The solid fill of each cell style (index = the cell's s attribute).
List<String> _fills(String styles) {
  final fills = <String>[
    for (final m in RegExp(r'<fill>([\s\S]*?)</fill>|<fill/>').allMatches(
      RegExp(r'<fills[^>]*>([\s\S]*?)</fills>').firstMatch(styles)?.group(1) ??
          '',
    ))
      _fillOf(m[1] ?? ''),
  ];
  final xfs =
      RegExp(r'<cellXfs[^>]*>([\s\S]*?)</cellXfs>')
          .firstMatch(styles)
          ?.group(1) ??
      '';
  return [
    for (final m in RegExp(r'<xf\b([^>]*?)/?>').allMatches(xfs))
      () {
        final id = int.tryParse(
          RegExp(r'fillId="(\d+)"').firstMatch(m[1]!)?.group(1) ?? '',
        );
        return id != null && id < fills.length ? fills[id] : '';
      }(),
  ];
}

String _fillOf(String xml) {
  if (!RegExp(r'patternType="solid"').hasMatch(xml)) return '';
  final fg = RegExp(r'<fgColor\b([^>]*)/?>').firstMatch(xml)?.group(1) ?? '';
  final theme = RegExp(r'theme="(\d+)"').firstMatch(fg)?.group(1);
  if (theme != null) return 'theme:$theme';
  final rgb = RegExp(r'rgb="([0-9A-Fa-f]{6,8})"').firstMatch(fg)?.group(1);
  return rgb == null ? '' : 'rgb:${rgb.toUpperCase()}';
}

/// Green, the colour Bakım_Planı uses for "planned that year": theme
/// colour 9 (accent 6, green in the Office theme) or a green RGB.
bool isGreenFill(String fill) {
  if (fill == 'theme:9') return true;
  if (!fill.startsWith('rgb:')) return false;
  final h = fill.substring(4);
  final x = h.length == 8 ? h.substring(2) : h;
  final r = int.parse(x.substring(0, 2), radix: 16);
  final g = int.parse(x.substring(2, 4), radix: 16);
  final b = int.parse(x.substring(4, 6), radix: 16);
  return g > r + 30 && g > b + 30;
}
