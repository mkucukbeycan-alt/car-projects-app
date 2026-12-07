import 'package:carprojects/calc.dart';
import 'package:carprojects/importer.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/reimport.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_money/garage_money.dart';

import 'xlsx_builder.dart';

/// A small workbook laid out like the real ones, with made-up numbers.
final _usd = 1000000 / 40 + 4000 / 40 + 150 + 500 * 43 / 41;
final _eur = 1000000 / 42 + 4000 / 42 + 150 * 41 / 43 + 500;

final book = buildXlsx({
  'Harcamalar': [
    [
      'No',
      'Harcama Kalemi',
      'Tutar',
      'Para Birimi',
      'Tarih',
      'USD/TL',
      'EUR/TL',
      'Tutar (USD)',
      'Tutar (EUR)',
      null,
      null,
      'Harcama (TL)',
      0.35,
      'Mevduat Kazanç (TL)',
    ],
    [1, 'Araç', 1000000, 'TL', DateTime(2025, 1, 2)],
    [
      2,
      'Yağ değişimi',
      4000,
      'TL',
      DateTime(2025, 1, 2),
      null,
      null,
      null,
      null,
      'Bakım',
    ],
    [
      3,
      'Karbüratör',
      const F('100*1.5', 150),
      'USD',
      DateTime(2025, 1, 6),
      null,
      null,
      null,
      null,
      'V8',
    ],
    [4, 'Boya', 500, 'EUR', DateTime(2025, 1, 6)],
    [5, 'Not paid yet', null, 'TL', DateTime(2025, 1, 10)],
    [],
    [
      null,
      null,
      null,
      null,
      null,
      null,
      'Toplam',
      F('SUM(H2:H7)', _usd),
      F('SUM(I2:I7)', _eur),
    ],
    [
      null,
      null,
      null,
      null,
      null,
      null,
      'Bakım vb.',
      const F('SUMIFS(H2:H7,J2:J7,"Bakım")', 100.0),
    ],
    [
      null,
      null,
      null,
      null,
      null,
      null,
      'V8 İlave',
      const F('SUMIFS(H2:H7,J2:J7,"V8")', 150.0),
    ],
  ],
  'Bütçe': [
    ['No', 'Bütçe Kalemi', 'Bütçelenen', 'Harcanan', 'Kalan', 'Para Birimi'],
    [
      1,
      'Karbüratör işi',
      300,
      const F('Harcamalar!H4', 150),
      null,
      'USD',
      null,
      null,
      null,
      'V8',
    ],
    [2, 'Direksiyon kutusu', const F('6000*0', 0), 0, null, 'TL'],
    [3, 'PPF kaplama', null, 0, null, 'TL'],
    [4, 'Jant boyama', 8000, 8000, null, 'TL'],
  ],
  'Kur': [
    [
      'Tarih',
      'TP DK USD A YTL',
      'x',
      'x',
      'x',
      'TP DK USD A EF YTL',
      'x',
      'TP DK EUR A EF YTL',
    ],
    [DateTime(2025, 1, 2), 40.1, 0, 0, 0, 40, 0, 42],
    [DateTime(2025, 1, 6), 41.1, 0, 0, 0, 41, 0, 43],
  ],
  'Yapılanlar': [
    ['Bakım'],
  ],
});

void main() {
  final p = parseWorkbook('Test.xlsx', book);
  Map<String, dynamic> cost(String id) =>
      p.costs.firstWhere((c) => c['id'] == id);

  test('costs: types, project, formula, ids', () {
    expect(p.costs.length, 4);
    expect(cost('x1')['type'], 'purchase');
    expect(cost('x2')['type'], 'maintenance');
    expect(cost('x2').containsKey('project'), isFalse);
    expect(cost('x3')['type'], 'restoration');
    expect(cost('x3')['project'], 'V8');
    expect(cost('x3')['tutar'], 150);
    expect(cost('x3')['tutarF'], '=100*1.5');
    expect(cost('x4')['pb'], 'EUR');
    expect(cost('x4')['tarih'], '2025-01-06');
    expect(p.projects, ['V8']);
    expect(p.faiz, .35);
    expect(p.purchase!['tutar'], 1000000);
    expect(p.notes.any((n) => n.contains('Yapılanlar')), isTrue);
    expect(p.notes.any((n) => n.contains('1 row')), isTrue);
  });

  test('budget: links, cancelled, unpriced, typed by hand', () {
    Map<String, dynamic> b(String id) =>
        p.budgets.firstWhere((x) => x['id'] == id);
    expect(p.budgets.length, 4);
    expect(cost('x3')['budget'], 'b1');
    expect(b('b1')['project'], 'V8');
    expect(b('b2')['cancelled'], isTrue);
    expect(b('b2')['tutar'], 6000);
    expect(b('b3')['tutar'], isNull);
    expect(b('b4')['spentManual'], 8000);
  });

  test('rates come from the efektif alış columns', () {
    expect(p.rates.length, 2);
    expect(p.rates.first.usd, 40);
    expect(p.rates.last.eur, 43);
  });

  test('app totals match the totals Excel saved', () {
    final m = Money(p.rates, today: '2025-02-01');
    final car = Car('c', {'faiz': p.faiz});
    final costs = [for (final c in p.costs) Cost(c['id'], c)];
    final budgets = [for (final b in p.budgets) Budget(b['id'], b)];
    final t = carTotals(car, costs, budgets, m);
    expect(t.all.usd, closeTo(p.xlUsd!, 1e-6));
    expect(t.all.eur, closeTo(p.xlEur!, 1e-6));
    expect(
      t.byType[CostType.maintenance]!.usd,
      closeTo(p.xlTagUsd['Bakım']!, 1e-6),
    );
    expect(t.byProject['V8']!.usd, closeTo(p.xlTagUsd['V8']!, 1e-6));
    expect(t.byType[CostType.purchase]!.usd, 25000);

    // b1: 300 USD planned, 150 linked → 150 left. b4: fully spent by hand.
    final l1 = budgetLine(budgets.firstWhere((b) => b.id == 'b1'), costs, m);
    expect(l1.spent, 150);
    expect(l1.left, 150);
    final l4 = budgetLine(budgets.firstWhere((b) => b.id == 'b4'), costs, m);
    expect(l4.done, isTrue);
    expect(t.openBudgets, 1);
    expect(t.budgetLeft, 150);
    expect(t.projected, closeTo(_usd + 150, 1e-6));

    // The same car reported in EUR: totals and budget left in euros.
    final eurCar = Car('c', {'faiz': p.faiz, 'currency': 'EUR'});
    final te = carTotals(eurCar, costs, budgets, m);
    expect(te.spent, closeTo(_eur, 1e-6));
    expect(te.budgetLeft, closeTo(150 * 41 / 43, 1e-6));
    expect(te.projected, closeTo(_eur + 150 * 41 / 43, 1e-6));
  });

  test('not an Excel file', () {
    expect(
      () => parseWorkbook('x.xlsx', buildXlsx({'Sheet1': []}).sublist(0, 10)),
      throwsFormatException,
    );
    expect(
      () => parseWorkbook(
        'x.xlsx',
        buildXlsx({
          'Sheet1': [
            ['a'],
          ],
        }),
      ),
      throwsFormatException,
    );
  });

  test('guessType', () {
    expect(guessType('Motor yağı ve filtre'), CostType.maintenance);
    expect(guessType('Araç'), CostType.purchase);
    expect(guessType('Krom tampon'), isNull);
  });

  group('re-import (Phase 2)', () {
    var n = 0;
    String newId() => 'n${++n}';
    ReimportPlan again(Map<XlKind, List<AppRecord>> app) => planReimport(
      budgets: p.budgets,
      costs: p.costs,
      maint: p.maint,
      jobs: p.jobs,
      appBudgets: app[XlKind.budget] ?? const [],
      appCosts: app[XlKind.cost] ?? const [],
      appMaint: app[XlKind.maint] ?? const [],
      appJobs: app[XlKind.job] ?? const [],
      newId: newId,
    );

    test('import, then the same file again: nothing to review', () {
      final (w, _) = reimportWrites(again(const {}), ReimportChoices());
      final app = <XlKind, List<AppRecord>>{};
      for (final x in w) {
        app.putIfAbsent(x.kind, () => []).add(AppRecord(x.docId, x.data));
      }
      final p2 = again(app);
      expect(p2.rows.every((r) => r.status == RowStatus.same), isTrue);
      expect(p2.toReview, 0);
      // Excel totals still match on what was written.
      final m = Money(p.rates);
      final car = Car('', {'faiz': p.faiz, 'stopaj': p.stopaj});
      final written = [for (final r in app[XlKind.cost]!) Cost(r.id, r.data)];
      final t = carTotals(car, written, const [], m);
      expect(t.all.usd, closeTo(_usd, 0.01));
      expect(t.all.eur, closeTo(_eur, 0.01));
      // The budget link from the Harcanan formula follows the new ids.
      final carb = written.firstWhere((c) => c.item == 'Karbüratör');
      final b1 = app[XlKind.budget]!.firstWhere(
        (b) => b.data['item'] == 'Karbüratör işi',
      );
      expect(carb.budget, b1.id);
    });

    test(
      'records from an import before Phase 2: unchanged file, no review',
      () {
        // What the old importer stored: the sheet rows under x1, b1, ...
        AppRecord old(Map<String, dynamic> r) =>
            AppRecord(r['id'] as String, {...r}..remove('id'));
        final p2 = again({
          XlKind.cost: [for (final c in p.costs) old(c)],
          XlKind.budget: [for (final b in p.budgets) old(b)],
        });
        expect(p2.rows.every((r) => r.status == RowStatus.same), isTrue);
        expect(p2.toReview, 0);
        // Ids stay as they were.
        expect(p2.of(XlKind.cost).map((r) => r.docId).toSet(), {
          for (final c in p.costs) c['id'],
        });
      },
    );
  });
}
