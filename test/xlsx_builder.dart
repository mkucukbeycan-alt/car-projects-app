// Builds small .xlsx files in memory for tests: no real data in the repo.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// A formula cell with the value Excel would have saved for it.
class F {
  final String formula;
  final Object? cached;
  const F(this.formula, this.cached);
}

/// A cell with a solid fill: 'green' (theme 9), 'pink' or 'yellow' (RGB).
class Fill {
  final Object? value;
  final String colour;
  const Fill(this.value, this.colour);
}

const _styleOf = {'green': 1, 'pink': 2, 'yellow': 3};

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// [sheets]: sheet name -> rows (row 1 first), each a list of cell values
/// from column A. Values: num, String, DateTime (saved as a day number), F, null.
Uint8List buildXlsx(Map<String, List<List<Object?>>> sheets) {
  final a = Archive();
  void add(String name, String text) {
    final b = utf8.encode(text);
    a.addFile(ArchiveFile(name, b.length, b));
  }

  String col(int i) {
    var n = i + 1, s = '';
    while (n > 0) {
      final r = (n - 1) % 26;
      s = String.fromCharCode(65 + r) + s;
      n = (n - 1) ~/ 26;
    }
    return s;
  }

  String cell(String ref, Object? v) {
    if (v is Fill) {
      final st = _styleOf[v.colour]!;
      final inner = cell(ref, v.value);
      return inner.isEmpty
          ? '<c r="$ref" s="$st"/>'
          : inner.replaceFirst('<c r="$ref"', '<c r="$ref" s="$st"');
    }
    if (v == null) return '';
    if (v is DateTime) {
      final d = v.toUtc().difference(DateTime.utc(1899, 12, 30)).inDays;
      return '<c r="$ref"><v>$d</v></c>';
    }
    if (v is num) return '<c r="$ref"><v>$v</v></c>';
    if (v is F) {
      final c = v.cached;
      final t = c is String ? ' t="str"' : '';
      final val = c == null ? '' : '<v>${_esc('$c')}</v>';
      return '<c r="$ref"$t><f>${_esc(v.formula)}</f>$val</c>';
    }
    return '<c r="$ref" t="inlineStr"><is><t>${_esc('$v')}</t></is></c>';
  }

  add(
    'xl/styles.xml',
    '<?xml version="1.0" encoding="UTF-8"?><styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<fills count="5"><fill><patternFill patternType="none"/></fill>'
        '<fill><patternFill patternType="gray125"/></fill>'
        '<fill><patternFill patternType="solid"><fgColor theme="9" tint="0.59"/><bgColor indexed="64"/></patternFill></fill>'
        '<fill><patternFill patternType="solid"><fgColor rgb="FFFFC7CE"/></patternFill></fill>'
        '<fill><patternFill patternType="solid"><fgColor rgb="FFFFFF00"/></patternFill></fill></fills>'
        '<cellXfs count="4"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/>'
        '<xf numFmtId="0" fontId="0" fillId="2" borderId="0" applyFill="1"/>'
        '<xf numFmtId="0" fontId="0" fillId="3" borderId="0" applyFill="1"/>'
        '<xf numFmtId="0" fontId="0" fillId="4" borderId="0" applyFill="1"/></cellXfs>'
        '</styleSheet>',
  );
  final names = sheets.keys.toList();
  add(
    'xl/workbook.xml',
    '<?xml version="1.0" encoding="UTF-8"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>'
        '${[for (var i = 0; i < names.length; i++) '<sheet name="${_esc(names[i])}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
        '</sheets></workbook>',
  );
  add(
    'xl/_rels/workbook.xml.rels',
    '<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '${[for (var i = 0; i < names.length; i++) '<Relationship Id="rId${i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet${i + 1}.xml"/>'].join()}'
        '</Relationships>',
  );
  for (var i = 0; i < names.length; i++) {
    final rows = sheets[names[i]]!;
    final body = StringBuffer();
    for (var r = 0; r < rows.length; r++) {
      body.write('<row r="${r + 1}">');
      for (var c = 0; c < rows[r].length; c++) {
        body.write(cell('${col(c)}${r + 1}', rows[r][c]));
      }
      body.write('</row>');
    }
    add(
      'xl/worksheets/sheet${i + 1}.xml',
      '<?xml version="1.0" encoding="UTF-8"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>$body</sheetData></worksheet>',
    );
  }
  return Uint8List.fromList(ZipEncoder().encode(a));
}
