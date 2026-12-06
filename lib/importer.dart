// Reads a car cost workbook (Harcamalar, Bütçe, Kur sheets) into records.
// Columns are found by their headers, so both workbooks work although their
// layouts differ a little (the 997 file has a EUR column, the Mustang not).
//
// Rules:
// - a row is a cost when it has a date and an amount;
// - "Araç" is the purchase of the car;
// - the tag column: "Bakım" means maintenance, any other tag (e.g. "V8") is
//   a project, and everything else is restoration & upgrade;
// - the numeric cell in the header row is the deposit interest (0.35);
// - Bütçe "Harcanan" formulas such as =Harcamalar!H49+Harcamalar!H50 link
//   those cost rows to the budget line; a zeroed budget (=6000*0) is cancelled;
// - Kur rows (EVDS export) add exchange rates.
import 'dart:typed_data';

import 'package:garage_money/garage_money.dart';

import 'edit.dart';
import 'models.dart';
import 'xlsx.dart';

class ImportPlan {
  final String fileName;
  final List<Map<String, dynamic>> costs = []; // each with 'id'
  final List<Map<String, dynamic>> budgets = []; // each with 'id'
  final List<Rate> rates = [];
  final List<String> projects = [];
  final List<String> notes = []; // things the user should know
  double? faiz;
  double stopaj = .12;

  /// Totals Excel saved last time, to compare with what the app computes.
  double? xlUsd, xlEur;
  final Map<String, double> xlTagUsd = {};

  ImportPlan(this.fileName);

  Map<String, dynamic>? get purchase {
    for (final c in costs) {
      if (c['type'] == CostType.purchase.key) return c;
    }
    return null;
  }

  int count(CostType t) => costs.where((c) => c['type'] == t.key).length;
}

String _norm(Object? v) => '${v ?? ''}'
    .toUpperCase()
    .replaceAll('İ', 'I')
    .replaceAll('Ü', 'U')
    .replaceAll('Ç', 'C')
    .replaceAll('Ş', 'S')
    .replaceAll('Ğ', 'G')
    .replaceAll('Ö', 'O')
    .replaceAll(RegExp(r'[^A-Z0-9()]'), '');

XSheet? _sheet(List<XSheet> all, String name) {
  for (final s in all) {
    if (_norm(s.name) == _norm(name)) return s;
  }
  return null;
}

/// Header row: the first row that has all of [need] (normalized).
(int, Map<String, String>)? _header(XSheet s, List<String> need) {
  final last = s.maxRow < 30 ? s.maxRow : 30;
  for (var r = 1; r <= last; r++) {
    final h = <String, String>{};
    for (final c in s.colsIn(r)) {
      final v = s.at(c, r)?.v;
      if (v is String) h.putIfAbsent(_norm(v), () => c);
    }
    if (need.every(h.containsKey)) return (r, h);
  }
  return null;
}

bool _isMaint(String tag) => _norm(tag) == 'BAKIM';

ImportPlan parseWorkbook(String fileName, Uint8List bytes) {
  final book = readXlsx(bytes);
  final p = ImportPlan(fileName);
  final hs = _sheet(book, 'Harcamalar');
  if (hs == null) {
    throw const FormatException('No "Harcamalar" sheet in this workbook.');
  }
  _costs(hs, p);
  final bs = _sheet(book, 'Bütçe');
  if (bs != null) _budget(bs, p);
  final ks = _sheet(book, 'Kur');
  if (ks != null) _rates(ks, p);
  for (final s in book) {
    if (![
      _norm('Harcamalar'),
      _norm('Bütçe'),
      _norm('Kur'),
    ].contains(_norm(s.name))) {
      p.notes.add(
        'Sheet "${s.name}" is not imported yet (comes in a later phase).',
      );
    }
  }
  return p;
}

void _costs(XSheet s, ImportPlan p) {
  final h = _header(s, ['TUTAR', 'PARABIRIMI', 'TARIH']);
  if (h == null) {
    throw const FormatException(
      'Harcamalar needs the columns Tutar, Para Birimi and Tarih.',
    );
  }
  final (hr, cols) = h;
  final cAmt = cols['TUTAR']!,
      cPb = cols['PARABIRIMI']!,
      cDate = cols['TARIH']!;
  final cNo = cols['NO'];
  // The item is the column right after No (its header is sometimes junk),
  // or right before the amount.
  final cItem = cNo != null
      ? colName(colIndex(cNo) + 1)
      : colName(colIndex(cAmt) - 1);
  final cUsd = cols['TUTAR(USD)'], cEur = cols['TUTAR(EUR)'];

  for (final c in s.colsIn(hr)) {
    final n = s.at(c, hr)?.n;
    if (n != null && n > 0 && n < 1) p.faiz = n.toDouble();
  }

  // Data rows: until the first total row (a "Toplam" label) or the end.
  var end = s.maxRow;
  for (var r = hr + 1; r <= s.maxRow; r++) {
    if (s.cells.entries.any(
      (e) =>
          e.value.v is String &&
          _norm(e.value.v) == 'TOPLAM' &&
          int.parse(e.key.replaceAll(RegExp(r'[A-Z]'), '')) == r,
    )) {
      end = r - 1;
      break;
    }
  }

  // The tag column: plain text in a column that is not one of the known ones.
  final known = {cNo, cItem, cAmt, cPb, cDate, ...cols.values};
  final tagCount = <String, int>{};
  for (var r = hr + 1; r <= end; r++) {
    for (final c in s.colsIn(r)) {
      final x = s.at(c, r)!;
      if (known.contains(c) || x.f != null || x.v is! String) continue;
      tagCount[c] = (tagCount[c] ?? 0) + 1;
    }
  }
  final cTag = tagCount.isEmpty
      ? null
      : (tagCount.entries.toList()..sort((a, b) => b.value - a.value))
            .first
            .key;

  final seen = <String>{};
  var noDate = 0;
  for (var r = hr + 1; r <= end; r++) {
    final amt = s.at(cAmt, r);
    final date = parseDate(s.v(cDate, r));
    final item = s.at(cItem, r)?.s ?? '';
    if (amt?.n == null) {
      if (item.isNotEmpty && date != null) noDate++;
      continue;
    }
    if (date == null) {
      noDate++;
      continue;
    }
    final tag = cTag == null ? '' : (s.at(cTag, r)?.s ?? '');
    final no = s.at(cNo ?? '', r)?.n?.toInt();
    var id = no != null ? 'x$no' : 'r$r';
    if (!seen.add(id)) {
      id = 'r$r';
      seen.add(id);
    }
    final type = _norm(item) == 'ARAC'
        ? CostType.purchase
        : _isMaint(tag)
        ? CostType.maintenance
        : CostType.restoration;
    final project = tag.isEmpty || _isMaint(tag) ? '' : tag;
    if (project.isNotEmpty && !p.projects.contains(project)) {
      p.projects.add(project);
    }
    final pb = (s.at(cPb, r)?.s ?? 'TL').toUpperCase();
    p.costs.add({
      'id': id,
      'item': item,
      'tutar': amt!.n!.toDouble(),
      if (amt.f != null) 'tutarF': '=${amt.f}',
      'pb': pb == 'TRY' || pb == 'YTL' ? 'TL' : pb,
      'tarih': date,
      'type': type.key,
      if (project.isNotEmpty) 'project': project,
      'src': 'xlsx',
      'no': ?no,
      'row': r,
    });
  }
  if (noDate > 0) {
    p.notes.add('$noDate row(s) have no date or no amount and were skipped.');
  }

  // What Excel showed last time, to check the import against.
  for (final MapEntry(key: ref, value: x) in s.cells.entries) {
    final f = x.f;
    final n = x.n;
    if (f == null || n == null) continue;
    final col = ref.replaceAll(RegExp(r'\d'), '');
    final sum = RegExp(r'^SUM\(([A-Z]+)\d+:\1\d+\)$').firstMatch(f);
    if (sum != null && sum[1] == col) {
      if (col == cUsd) p.xlUsd ??= n.toDouble();
      if (col == cEur) p.xlEur ??= n.toDouble();
    }
    final ifs = RegExp(
      r'^SUMIFS\(([A-Z]+)\d+:\1\d+,[A-Z]+\d+:[A-Z]+\d+,"([^"]+)"\)$',
    ).firstMatch(f);
    if (ifs != null && ifs[1] == cUsd && col == cUsd) {
      p.xlTagUsd[ifs[2]!] = n.toDouble();
    }
  }
}

final _ref = RegExp(r"Harcamalar'?!\$?([A-Z]+)\$?(\d+)");

void _budget(XSheet s, ImportPlan p) {
  final h = _header(s, ['BUTCEKALEMI', 'BUTCELENEN', 'PARABIRIMI']);
  if (h == null) {
    p.notes.add('Bütçe sheet found, but without the usual headers; skipped.');
    return;
  }
  final (hr, cols) = h;
  final cItem = cols['BUTCEKALEMI']!,
      cPlan = cols['BUTCELENEN']!,
      cPb = cols['PARABIRIMI']!;
  final cSpent = cols['HARCANAN'], cNo = cols['NO'];
  final byRow = {for (final c in p.costs) c['row'] as int: c};
  // A text cell to the right of the known columns is a tag, as on Harcamalar.
  final known = cols.values.toSet();
  var cancelled = 0;
  for (var r = hr + 1; r <= s.maxRow; r++) {
    final item = s.at(cItem, r)?.s ?? '';
    final plan = s.at(cPlan, r);
    if (item.isEmpty) continue; // unpriced lines are kept: ideas to price later
    if (_norm(item).startsWith('TOPLAM')) break;
    final no = s.at(cNo ?? '', r)?.n?.toInt();
    final id = no != null ? 'b$no' : 'br$r';
    final f = plan?.f ?? '';
    final isCancelled =
        (plan?.n ?? 0) == 0 && RegExp(r'\*\s*0(\.0*)?$').hasMatch(f);
    if (isCancelled) cancelled++;
    String tag = '';
    for (final c in s.colsIn(r)) {
      final x = s.at(c, r)!;
      if (!known.contains(c) && x.f == null && x.v is String && c != cNo) {
        tag = x.s;
      }
    }
    double? manual;
    final spent = cSpent == null ? null : s.at(cSpent, r);
    if (spent != null) {
      final refs = _ref.allMatches(spent.f ?? '').toList();
      for (final m in refs) {
        final c = byRow[int.parse(m[2]!)];
        if (c != null) c['budget'] = id;
      }
      if (refs.isEmpty && (spent.n ?? 0) != 0) {
        manual = spent.n!.toDouble();
      }
    }
    final pb = (s.at(cPb, r)?.s ?? 'TL').toUpperCase();
    p.budgets.add({
      'id': id,
      'item': item,
      'tutar': isCancelled ? _plannedBeforeZero(f) : plan?.n?.toDouble(),
      if (f.isNotEmpty) 'tutarF': '=$f',
      'pb': pb == 'TRY' || pb == 'YTL' ? 'TL' : pb,
      if (isCancelled) 'cancelled': true,
      'spentManual': ?manual,
      if (tag.isNotEmpty && !_isMaint(tag)) 'project': tag,
      'src': 'xlsx',
      'no': ?no,
    });
  }
  if (cancelled > 0) {
    p.notes.add(
      '$cancelled budget line(s) are zeroed in the sheet; kept as cancelled.',
    );
  }
}

/// "6000*0" → 6000: the amount that was planned before it was cancelled.
double _plannedBeforeZero(String f) {
  final a = parseAmt(f.replaceAll(RegExp(r'\*\s*0(\.0*)?$'), ''));
  return a.v ?? 0;
}

void _rates(XSheet s, ImportPlan p) {
  final h = _header(s, ['TARIH']);
  if (h == null) return;
  final (hr, hc) = h;
  final cd = hc['TARIH']!;
  String? cu, ce;
  for (final c in s.colsIn(hr)) {
    final n = _norm(s.at(c, hr)?.v);
    if (n.contains('USDAEF')) cu = c;
    if (n.contains('EURAEF')) ce = c;
  }
  if (cu == null || ce == null) return;
  for (var r = hr + 1; r <= s.maxRow; r++) {
    final d = parseDate(s.v(cd, r));
    final u = s.at(cu, r)?.n, e = s.at(ce, r)?.n;
    if (d != null && u != null && e != null && u > 0 && e > 0) {
      p.rates.add(Rate(d, u.toDouble(), e.toDouble()));
    }
  }
}
