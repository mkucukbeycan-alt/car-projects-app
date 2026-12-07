// Phase 5 (ADR-5, ADR-8): maintenance lifecycle.
import 'package:carprojects/importer.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/plan.dart';
import 'package:carprojects/reimport.dart';
import 'package:carprojects/review.dart';
import 'package:carprojects/xlsx.dart';
import 'package:carprojects/screens/maint.dart';
import 'package:carprojects/screens/maint_review.dart';
import 'package:carprojects/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'xlsx_builder.dart';

class _Db implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

final oilChange = MaintItem('m1', {
  'item': 'Motor yağı ve filtre değişimi',
  'group': 'PERİYODİK BAKIM',
  'every': 'Yılda 1 / 10.000 km',
  'years': 1,
  'km': 10000,
});
final topUp = MaintItem('m2', {
  'item': 'Motor yağı ekleme (top-up)',
  'group': 'PERİYODİK BAKIM',
  'condition': true,
});

Job job(String id, String date, List<String> maint, {int? km}) => Job(id, {
  'tarih': date,
  'title': 'Service',
  'type': 'maintenance',
  'maint': maint,
  'km': ?km,
});

final book = buildXlsx({
  'Harcamalar': [
    ['No', 'Harcama Kalemi', 'Tutar', 'Para Birimi', 'Tarih'],
    [1, 'Araç', 1000, 'TL', DateTime(2025, 1, 2)],
  ],
  'Bakım_Planı': [
    ['İşlem', 'Periyot', 2024, 2025, 2026, 2027],
    ['PERİYODİK BAKIM'],
    [
      'Motor yağı ve filtre',
      'Yılda 1',
      const Fill('✓', 'yellow'),
      const Fill('✓', 'green'),
      const Fill(null, 'green'),
      const Fill(null, 'green'),
    ],
    [
      'Buji',
      '4 Yılda 1',
      const Fill(null, 'pink'),
      const Fill(null, 'yellow'),
      null,
      const Fill(null, 'green'),
    ],
  ],
});

void main() {
  test('green cells become planned years; pink and yellow mean nothing', () {
    final p = parseWorkbook('997.xlsx', book);
    final oil = p.maint.firstWhere((m) => m['item'] == 'Motor yağı ve filtre');
    final plugs = p.maint.firstWhere((m) => m['item'] == 'Buji');
    expect(oil['planned'], [2025, 2026, 2027]);
    expect(oil['done'], ['2024', '2025']);
    expect(oil['group'], 'PERİYODİK BAKIM');
    expect(plugs['planned'], [2027]);
    expect(plugs['done'], isEmpty);
    expect(isGreenFill('rgb:FF92D050'), isTrue);
    expect(isGreenFill('rgb:FFFFC7CE'), isFalse);
    expect(isGreenFill('rgb:FFFFFF00'), isFalse);
  });

  test('planned years go through the re-import preview, never silently', () {
    final p = parseWorkbook('997.xlsx', book);
    final row = p.maint.firstWhere((m) => m['item'] == 'Motor yağı ve filtre');
    // An app record imported before Phase 5: no planned years, no baseline.
    final app = {
      ...row,
      'planned': null,
      'xl': {
        for (final f in xlFields[XlKind.maint]!)
          if (f != 'planned') f: row[f],
      },
    }..remove('id');
    app['srcKey'] = srcKeyOf(XlKind.maint, row);
    var n = 0;
    final plan = planReimport(
      costs: const [],
      budgets: const [],
      maint: [row],
      jobs: const [],
      appCosts: const [],
      appBudgets: const [],
      appMaint: [AppRecord('m1', app)],
      appJobs: const [],
      newId: () => 'new${n++}',
    );
    final r = plan.rows.firstWhere((r) => r.kind == XlKind.maint);
    expect(r.diffs.map((d) => d.field), contains('planned'));
  });

  test('correcting a Work done date moves the next due year', () {
    expect(
      dueOf(
        oilChange,
        '2026-12-07',
        jobs: [
          job('j', '2025-05-01', ['m1']),
        ],
      ).year,
      2026,
    );
    expect(
      dueOf(
        oilChange,
        '2026-12-07',
        jobs: [
          job('j', '2026-05-01', ['m1']),
        ],
      ).year,
      2027,
    );
  });

  test('a year-only date gives a due year, never a day', () {
    final d = dueOf(
      oilChange,
      '2026-12-07',
      jobs: [
        job('j', '2025', ['m1']),
      ],
    );
    expect(d.year, 2026);
    expect(d.state, DueState.thisYear);
    expect(d.last, '2025');
  });

  test('legacy ticks still count until they are moved', () {
    final m = MaintItem('m1', {
      ...oilChange.data,
      'done': ['2024'],
    });
    expect(dueOf(m, '2026-12-07').year, 2025);
    expect(dueOf(m, '2026-12-07').state, DueState.overdue);
  });

  test('recurring items are never completed: the next one is always due', () {
    final d = dueOf(
      oilChange,
      '2026-12-07',
      jobs: [
        job('j', '2026-11-01', ['m1']),
      ],
    );
    expect(d.state, DueState.soon);
    expect(d.year, 2027);
  });

  test('top-up and oil change are independent', () {
    final jobs = [
      job('t', '2026-11-01', ['m2'], km: 99000),
    ];
    expect(dueOf(oilChange, '2026-12-07', jobs: jobs).state, DueState.unknown);
    expect(dueOf(topUp, '2026-12-07', jobs: jobs).state, DueState.condition);
    expect(doneHistory(topUp, jobs).single.km, 99000);
    expect(
      suggestMaint('Oil top-up 0.5 L motor yağı ekleme', [
        oilChange,
        topUp,
      ]).first.id,
      'm2',
    );
  });

  test('km due comes from the last Work done with a km', () {
    final d = dueOf(
      oilChange,
      '2026-12-07',
      carKm: 112000,
      jobs: [
        job('j', '2026-03-01', ['m1'], km: 101000),
      ],
    );
    expect(d.state, DueState.overdue);
    expect(d.km, 111000);
  });

  test('planned this year shows until it is done', () {
    final m = MaintItem('m1', {
      ...oilChange.data,
      'planned': [2026],
    });
    expect(dueOf(m, '2026-02-01').plannedThisYear, isTrue);
    expect(
      dueOf(
        m,
        '2026-12-07',
        jobs: [
          job('j', '2026-06', ['m1']),
        ],
      ).plannedThisYear,
      isFalse,
    );
    final h = doneHistory(m, [
      job('j', '2026-06', ['m1']),
    ]);
    expect(gridCell(m, h, 2026), GridCell.plannedDone);
    expect(gridCell(m, h, 2027), GridCell.none);
  });

  test('wishlist items that read like work done are proposed, not moved', () {
    WishItem w(String t, [String status = 'Open', bool reviewed = false]) =>
        WishItem('w', {'title': t, 'status': status, 'reviewed': reviewed});
    expect(looksDone(w('Oil top-up 0.5 L')), isTrue);
    expect(looksDone(w('Motor yağı eklendi')), isTrue);
    expect(looksDone(w('Kayser AOS')), isFalse);
    expect(looksDone(w('Oil top-up 0.5 L', 'Done')), isFalse);
    expect(looksDone(w('Oil top-up 0.5 L', 'Open', true)), isFalse);
    expect(w('x', 'Planned').active, isTrue);
    expect(w('x', 'In progress').active, isTrue);
    expect(w('x', 'Dropped').active, isFalse);
  });

  test(
    'a tick and a Yapılanlar job of the same service are proposed as one',
    () {
      final jobs = [
        Job('y1', {
          'tarih': '2025-04-12',
          'title': 'Periyodik bakım: motor yağı ve filtre',
        }),
        Job('y2', {'tarih': '2025-08-01', 'title': 'Cam silecek'}),
      ];
      expect(suggestJob(oilChange, '2025', jobs)?.id, 'y1');
      expect(suggestJob(oilChange, '2024', jobs), isNull);
      expect(
        legacyEntries([
          MaintItem('m', {
            'done': ['2024', '2025'],
          }),
        ]).length,
        2,
      );
    },
  );

  Store store() {
    final st = Store('u', db: _Db());
    st.carsLoaded = true;
    st.cars = [
      Car('p', {'name': '997'}),
    ];
    st.maint['p'] = [
      MaintItem('m1', {
        ...oilChange.data,
        'done': ['2024'],
        'planned': [2026],
      }),
      topUp,
    ];
    st.jobs['p'] = [
      Job('y1', {'tarih': '2024-04-12', 'title': 'Motor yağı ve filtre'}),
    ];
    st.wish['p'] = [
      WishItem('w1', {'title': 'Oil top-up 0.5 L', 'from': 'ChatGPT'}),
      WishItem('w2', {'title': 'Kayser AOS', 'status': 'Planned'}),
    ];
    return st;
  }

  testWidgets('review page proposes; it changes nothing by itself', (t) async {
    final st = store();
    t.view.physicalSize = const Size(1200, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      StoreScope(
        store: st,
        child: MaterialApp(home: MaintReviewPage(car: st.cars.first)),
      ),
    );
    expect(reviewCount(st, st.cars.first), 2);
    expect(find.text('Oil top-up 0.5 L'), findsOneWidget);
    expect(find.text('Kayser AOS'), findsNothing);
    expect(find.textContaining('Probably the same service'), findsOneWidget);
    expect(find.text('Link to that record'), findsOneWidget);
    expect(st.maintOf('p').first.done, ['2024']);
  });

  testWidgets('year grid shows planned and done', (t) async {
    final st = store();
    t.view.physicalSize = const Size(1600, 1200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      StoreScope(
        store: st,
        child: MaterialApp(home: MaintGridPage(car: st.cars.first)),
      ),
    );
    expect(find.text('2024'), findsOneWidget);
    expect(find.text('2026'), findsOneWidget);
    expect(find.text('✓'), findsOneWidget);
    expect(find.textContaining('(when needed)'), findsOneWidget);
  });
}
