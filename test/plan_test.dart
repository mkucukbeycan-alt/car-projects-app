import 'package:carprojects/calc.dart';
import 'package:carprojects/importer.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/plan.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_money/garage_money.dart';

import 'xlsx_builder.dart';

/// A made-up workbook with a maintenance plan, jobs and a margin.
final book = buildXlsx({
  'Harcamalar': [
    ['No', 'Harcama Kalemi', 'Tutar', 'Para Birimi', 'Tarih'],
    [1, 'Araç', 1000000, 'TL', DateTime(2025, 1, 2)],
    [2, 'Yağ değişimi', 4000, 'TL', DateTime(2025, 1, 2)],
    [3, 'Boya', 500, 'EUR', DateTime(2025, 1, 6)],
    [],
    [null, 'Kar marjı', 0.2],
  ],
  'Bakım_Planı': [
    ['Bakım Planı'],
    ['Kalem', 'Periyot', 2024, 2025, 2026],
    ['MOTOR'],
    ['Motor yağı', 'Yılda 1', 'x', null, 'x'],
    ['Buji', '4 Yılda 1 / 60.000 km', 1],
    ['Fren hidroliği', '2 Yılda 1'],
  ],
  'Yapılanlar': [
    ['Tarih', 'BAKIM', 'TL', null, 'Tarih', 'RESTORASYON', 'TL'],
    [
      DateTime(2025, 1, 2),
      'Ocak servisi',
      null,
      null,
      DateTime(2025, 1, 6),
      'Boya işi',
    ],
    [
      null,
      'Yağ',
      const F('Harcamalar!C3', 4000),
      null,
      null,
      'Kapı boyası',
      const F('Harcamalar!C4*1', 500),
    ],
    [null, 'Filtre', 750],
    [DateTime(2025, 6, 1), 'Yaz servisi'],
    [null, 'Silecek', 300],
  ],
});

MaintItem item(String every, List<String> done, {int? km}) {
  final (y, k) = parseInterval(every);
  return MaintItem('m', {
    'item': 'x',
    'every': every,
    'years': ?y,
    'km': km ?? k,
    'done': done,
  });
}

void main() {
  test('parseInterval reads the ways intervals are written', () {
    expect(parseInterval('Yılda 1'), (1, null));
    expect(parseInterval('2 Yılda 1'), (2, null));
    expect(parseInterval('8 Yılda 1 / 90.000 km'), (8, 90000));
    expect(parseInterval('Every 2 years'), (2, null));
    expect(parseInterval('10000 km'), (null, 10000));
    expect(parseInterval('50.000 - 75.000 km'), (null, 50000));
    expect(parseInterval(''), (null, null));
  });

  test('dueOf by year', () {
    const today = '2026-06-01';
    expect(dueOf(item('Yılda 1', ['2024']), today).state, DueState.overdue);
    expect(dueOf(item('Yılda 1', ['2025']), today).state, DueState.thisYear);
    expect(dueOf(item('2 Yılda 1', ['2025']), today).state, DueState.soon);
    expect(dueOf(item('4 Yılda 1', ['2025-03-01']), today).state, DueState.ok);
    expect(dueOf(item('Yılda 1', []), today).state, DueState.unknown);
    expect(dueOf(item('', []), today).state, DueState.none);
    expect(dueOf(item('2 Yılda 1', ['2025']), today).year, 2027);
  });

  test('dueOf by km beats the calendar', () {
    final m = item('4 Yılda 1 / 10.000 km', ['2025-01-01|80000']);
    expect(m.lastKm, 80000);
    final d = dueOf(m, '2026-06-01', carKm: 91000);
    expect(d.state, DueState.overdue);
    expect(d.km, 90000);
    expect(dueOf(m, '2026-06-01', carKm: 85000).state, DueState.ok);
  });

  test('monthly garage costs repeat until today or the end date', () {
    final rent = GarageCost('g', {
      'item': 'Rent',
      'tutar': 100,
      'pb': 'TL',
      'tarih': '2026-01-31',
      'monthly': true,
    });
    expect(occurrences(rent, '2026-04-15'), [
      '2026-01-31',
      '2026-02-28',
      '2026-03-31',
    ]);
    final ended = GarageCost('g', {
      'tarih': '2026-01-10',
      'monthly': true,
      'until': '2026-02-20',
    });
    expect(occurrences(ended, '2026-12-01').length, 2);
    final once = GarageCost('g', {'tarih': '2027-01-01'});
    expect(occurrences(once, '2026-12-01'), isEmpty);
  });

  test('asking price = (spent + budget left) × (1 + margin)', () {
    final m = Money(const [Rate('2025-01-01', 40, 42)], today: '2025-02-01');
    Car car(double? margin) => Car('c', {'currency': 'USD', 'margin': ?margin});
    final costs = [
      Cost('a', {'tutar': 1000, 'pb': 'USD', 'tarih': '2025-01-02'}),
      Cost('b', {
        'tutar': 400,
        'pb': 'USD',
        'tarih': '2025-01-02',
        'project': 'V8',
      }),
    ];
    final budgets = [
      Budget('b1', {'item': 'Paint', 'tutar': 600, 'pb': 'USD'}),
    ];
    final t = carTotals(car(0.2), costs, budgets, m);
    expect(t.projected, closeTo(2000, 1e-6));
    expect(askingPrice(car(0.2), t), closeTo(2400, 1e-6));
    expect(askingPrice(car(0.2), t, without: 'V8'), closeTo(1920, 1e-6));
    expect(askingPrice(car(0), t), closeTo(2000, 1e-6));
    expect(askingPrice(car(null), t), isNull);
  });

  group('import', () {
    final p = parseWorkbook('Test.xlsx', book);

    test('margin', () => expect(p.margin, 0.2));

    test('maintenance plan', () {
      expect(p.maint.map((m) => m['item']), [
        'Motor yağı',
        'Buji',
        'Fren hidroliği',
      ]);
      expect(p.maint.every((m) => m['group'] == 'MOTOR'), isTrue);
      expect(p.maint[0]['done'], ['2024', '2026']);
      expect(p.maint[0]['years'], 1);
      expect(p.maint[1]['km'], 60000);
      expect(p.maint[1]['years'], 4);
      expect(p.maint[2]['done'], isEmpty);
    });

    test('jobs with lines linked to costs', () {
      expect(p.jobs.map((j) => j['id']), ['jm1', 'jm2', 'jr1']);
      final j = p.jobs.first;
      expect(j['tarih'], '2025-01-02');
      expect(j['title'], 'Ocak servisi');
      expect(j['type'], CostType.maintenance.key);
      final lines = j['lines'] as List;
      expect(lines.length, 2);
      expect(lines[0]['tutar'], 4000);
      expect(lines[0]['costIds'], ['x2']);
      expect(lines[1]['tutar'], 750);
      final r = p.jobs.last;
      expect(r['type'], CostType.restoration.key);
      expect((r['lines'] as List).single['costIds'], ['x3']);
    });
  });
}
