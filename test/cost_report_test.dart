// The car's cost report (owner 2026-12-16): the car and the total paid
// first, then spending since, by type, year and month, and per Work done.
// With SHOTS=1 this also writes screenshots
// (SHOTS=1 flutter test --update-goldens test/cost_report_test.dart).
import 'package:carprojects/models.dart';
import 'package:carprojects/report.dart';
import 'package:carprojects/screens/car_report.dart';
import 'package:carprojects/screens/vehicle.dart';
import 'package:carprojects/store.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_money/garage_money.dart';
import 'package:material_ui/material_ui.dart';

import 'parts_first_test.dart' show shots;
import 'parts_first_test.dart' as pf;
import 'stage3_test.dart' show carDoc, col, settleDown, uid;

const _rates = [Rate('2025-01-01', 36.0, 40.0), Rate('2026-01-01', 45.0, 50.0)];

Cost _c(String id, String item, double tl, String d, String type) =>
    Cost(id, {'item': item, 'tutar': tl, 'pb': 'TL', 'tarih': d, 'type': type});

final _car = Car('p', {'name': '997', 'currency': 'EUR', 'faiz': .35});

final _costs = [
  _c('buy', 'Araç', 4000000, '2025-03-14', 'purchase'),
  _c('s25', 'Bakım', 80000, '2025-03-27', 'maintenance'),
  _c('pads', 'Brembo pads', 10000, '2026-07-06', 'maintenance'),
  _c('struts', 'Bilstein B4 pair', 50000, '2026-07-09', 'restoration'),
  _c('paint', 'Paint advance', 100000, '2026-08-18', 'restoration'),
  _c('wax', 'Wax', 2000, '2026-09-05', 'restoration'),
];

final _jobs = [
  Job('j1', {
    'tarih': '2026-09-01',
    'title': 'Front strut replacement',
    'type': 'restoration',
    'lines': [
      {
        'item': 'Struts',
        'costIds': ['struts'],
      },
      {'item': 'Labour', 'tutar': 15000, 'pb': 'TL'},
    ],
  }),
  Job('j2', {
    'tarih': '2026-09-01',
    'title': 'Brake pads',
    'type': 'maintenance',
    'lines': [
      {
        'item': 'Pads',
        'costIds': ['pads'],
        'shares': {'pads': 4000},
      },
    ],
  }),
];

final _build = [
  BuildItem('strutL', {
    'name': 'Front left strut',
    'system': 'Chassis',
    'place': 'Fitted',
  }),
  BuildItem('pads', {
    'name': 'Front brake pads',
    'system': 'Chassis',
    'place': 'Fitted',
  }),
  BuildItem('bumper', {
    'name': 'Front bumper',
    'system': 'Body & exterior',
    'place': 'Fitted',
  }),
  BuildItem('aos', {
    'name': 'Air oil separator',
    'system': 'Engine',
    'place': 'Fitted',
  }),
];

final _items = [
  // Two struts bought with one cost: one fitted, one still in hand.
  Item('s1', {
    'name': 'Bilstein B4',
    'state': 'Fitted',
    'carId': 'p',
    'slot': 'strutL',
    'costCar': 'p',
    'cost': 'struts',
    'unitCost': 25000.0,
    'pb': 'TL',
  }),
  Item('s2', {
    'name': 'Bilstein B4',
    'state': 'In stock',
    'costCar': 'p',
    'cost': 'struts',
    'unitCost': 25000.0,
    'pb': 'TL',
  }),
  Item('pad1', {
    'name': 'Brembo pads',
    'state': 'Fitted',
    'carId': 'p',
    'slot': 'pads',
  }),
];

// The jobs again, with the parts they fitted, and a paint job touching
// the body and the engine bay.
final _jobsWithParts = [
  _jobs[0],
  Job('j2', {
    ..._jobs[1].data,
    'parts': [
      {'e': 'a', 'act': 'fitted', 'item': 'pad1', 'slot': 'pads'},
    ],
  }),
  Job('j3', {
    'tarih': '2026-08-20',
    'title': 'Paint',
    'type': 'restoration',
    'lines': [
      {
        'item': 'Paint',
        'costIds': ['paint'],
      },
    ],
    'parts': [
      {'e': 'a', 'act': 'removed', 'slot': 'bumper', 'fate': 'kept'},
      {'e': 'b', 'act': 'fitted', 'slot': 'aos'},
    ],
  }),
];

// A V8 project cost, kept apart from the rest of the car.
final _v8 = Cost('v8', {
  'item': 'Toploader gearbox',
  'tutar': 45000,
  'pb': 'TL',
  'tarih': '2026-10-01',
  'type': 'restoration',
  'project': 'V8',
});

void main() {
  final m = Money(_rates, today: '2026-12-16');

  group('projects and parts money', () {
    test('a project on its own, the rest of the car apart', () {
      final p = projectCosts(
        _car,
        [..._costs, _v8],
        m,
        const ReportPeriod.all(),
      );
      expect(p.keys.toSet(), {'', 'V8'});
      expect(p['V8']!.single.$2, closeTo(900, .01)); // 45,000 / 50
      expect(p['']!.any((x) => x.$1.id == 'buy'), isFalse); // car apart
      expect(p['']!.first.$1.id, 's25'); // biggest first: 80,000 TL in 2025
      final y25 = projectCosts(
        _car,
        [..._costs, _v8],
        m,
        const ReportPeriod.year('2025'),
      );
      expect(y25.containsKey('V8'), isFalse);
    });

    test('parts at what was paid: fitted and in hand apart', () {
      final r = partsMoney(_car, _items, _costs, const [], m);
      expect(r.total(r.fitted), closeTo(500, .01)); // 25,000 TL / 50
      expect(r.total(r.inHand), closeTo(500, .01)); // the spare strut
      expect(r.inHand.single.first.id, 's2');
      // The pads have no purchase: listed, value not known.
      final pads = r.fitted.firstWhere((g) => g.first.id == 'pad1');
      expect(pads.known, isFalse);
      expect(pads.value, 0);
    });

    test('without a unit cost a piece gets an equal part of its purchase', () {
      final two = [
        for (final id in ['a', 'b'])
          Item(id, {
            'name': 'Mount',
            'state': id == 'a' ? 'Fitted' : 'In stock',
            'carId': id == 'a' ? 'p' : '',
            'costCar': 'p',
            'cost': 'struts',
          }),
      ];
      final r = partsMoney(_car, two, _costs, const [], m);
      expect(r.total(r.fitted), closeTo(500, .01)); // 50,000 TL / 2 / 50
      expect(r.total(r.inHand), closeTo(500, .01));
    });
  });

  group('by system', () {
    final sys = costSystems(_car, _costs, _jobsWithParts, _build, _items);

    test('parts bought with a cost and fitted give their system', () {
      // Half the struts cost is fitted (Chassis); the other strut is in hand.
      expect(sys['struts'], {'Chassis': .5});
    });

    test(
      'a Work done gives the systems of the parts it fitted or took off',
      () {
        expect(sys['pads'], {'Chassis': .4}); // the job takes 4,000 of 10,000
        expect(sys['paint'], {'Body & exterior': .5, 'Engine': .5});
        expect(sys.containsKey('wax'), isFalse);
        expect(sys.containsKey('buy'), isFalse); // the car itself
      },
    );

    test('totals by system and what is not sorted', () {
      final r = systemsReport(_car, _costs, sys, m, const ReportPeriod.all());
      double of(String s) => r.sum(r.bySystem[s]!);
      expect(of('Chassis'), closeTo(500 + 80, .01));
      expect(of('Body & exterior'), closeTo(1000, .01));
      expect(of('Engine'), closeTo(1000, .01));
      // 2025 service, half the struts, 6,000 TL of the pads, the wax
      expect(r.sum(r.notSorted), closeTo(2000 + 500 + 120 + 40, .01));
      expect(r.total, closeTo(5240, .01));
      final maint = systemsReport(
        _car,
        _costs,
        sys,
        m,
        const ReportPeriod.all(),
        type: CostType.maintenance,
      );
      expect(maint.total, closeTo(2200, .01));
      expect(maint.bySystem.keys, ['Chassis']);
    });
  });

  group('report figures', () {
    test('car and total paid first, then spending since', () {
      final r = carReport(_car, _costs, m, const ReportPeriod.all());
      expect(r.bought, '2025-03-14');
      expect(r.carValue, closeTo(100000, .01)); // 4,000,000 / 40
      expect(r.sinceValue, closeTo(2000 + 200 + 1000 + 2000 + 40, .01));
      expect(r.total, closeTo(r.carValue + r.sinceValue, .001));
      expect(r.of(r.maint), closeTo(2200, .01));
      expect(r.of(r.resto), closeTo(3040, .01));
    });

    test('by year and by month leave the purchase out', () {
      final r = carReport(_car, _costs, m, const ReportPeriod.all());
      expect(r.byYear.keys.toSet(), {'2025', '2026'});
      expect(r.of(r.byYear['2025']!.$1), closeTo(2000, .01));
      expect(r.of(r.byYear['2025']!.$2), 0);
      expect(r.monthsYear, '2026');
      expect(r.of(r.byMonth['2026-07']!), closeTo(1200, .01));
      expect(r.byMonth.containsKey('2025-03'), isFalse);
    });

    test('a year shows only that year; the car only when bought in it', () {
      final r = carReport(_car, _costs, m, const ReportPeriod.year('2026'));
      expect(r.car.n, 0);
      expect(r.sinceValue, closeTo(3240, .01));
      expect(r.monthsYear, '2026');
      final r25 = carReport(_car, _costs, m, const ReportPeriod.year('2025'));
      expect(r25.carValue, closeTo(100000, .01));
      expect(r25.monthsYear, '2025');
    });

    test('last 12 months up to today', () {
      final r = carReport(_car, _costs, m, const ReportPeriod.last12());
      expect(r.sinceValue, closeTo(3240, .01));
      expect(r.car.n, 0);
    });

    test('maintenance a year since the car was bought', () {
      final r = carReport(_car, _costs, m, const ReportPeriod.all());
      final days = daysBetween('2025-03-14', '2026-12-16');
      expect(r.maintPerYear, closeTo(2200 / days * 365, .01));
    });

    test('per Work done: totals and what is in no Work done', () {
      final rows = jobRows(_car, _jobs, _costs, m, const ReportPeriod.all());
      expect(rows.map((r) => r.job.id), ['j1', 'j2']);
      expect(rows.first.total, closeTo(1000 + 300, .01)); // struts + labour
      expect(rows.last.total, closeTo(80, .01)); // 4,000 TL of the pads
      final (total, rest) = notInWorkDone(
        _car,
        _jobs,
        _costs,
        m,
        const ReportPeriod.year('2026'),
      );
      // paint + wax whole, 6,000 TL of the pads left
      expect(rest.map((x) => x.$1.id).toSet(), {'paint', 'wax', 'pads'});
      expect(rest.firstWhere((x) => x.$1.id == 'pads').$2, 6000);
      expect(total, closeTo(2000 + 40 + 120, .01));
    });

    test('years with costs or Work done, newest first', () {
      expect(reportYears(_costs, _jobs), ['2026', '2025']);
    });
  });

  group('screens', () {
    Future<Store> open(
      WidgetTester t,
      Widget Function(Store) page, {
      List<Cost> extra = const [],
    }) async {
      if (shots) await t.runAsync(pf.loadFonts);
      t.view.physicalSize = Size(1236, shots ? 3600 : 4800);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      late Store st;
      await t.runAsync(() async {
        final db = FakeFirebaseFirestore();
        await db.collection('users').doc(uid).collection('meta').doc('kur').set(
          {
            'rows': [
              for (final r in _rates) {'d': r.date, 'u': r.usd, 'e': r.eur},
            ],
          },
        );
        await carDoc(db, 'p').set({
          'name': 'Porsche 997.1',
          'currency': 'EUR',
          'faiz': .35,
          'ord': 1,
        });
        for (final c in [..._costs, ...extra]) {
          await carDoc(db, 'p').collection('costs').doc(c.id).set(c.data);
        }
        for (final j in _jobsWithParts) {
          await carDoc(db, 'p').collection('jobs').doc(j.id).set(j.data);
        }
        for (final b in _build) {
          await carDoc(db, 'p').collection('build').doc(b.id).set({
            'name': b.name,
            'system': b.system,
            'place': 'Fitted',
          });
        }
        for (final i in _items) {
          final d = {
            for (final k in [
              'name',
              'state',
              'carId',
              'slot',
              'costCar',
              'cost',
              'pb',
            ])
              k: ?{
                'name': i.name,
                'state': i.state,
                'carId': i.carId,
                'slot': i.slot,
                'costCar': i.costCar,
                'cost': i.cost,
                'pb': i.pb,
              }[k],
            'unitCost': ?i.unitCost,
          };
          await col(db, 'inventory').doc(i.id).set(d);
        }
        await col(db, 'garageSettings').doc('main').set({'showAll': false});
        await col(db, 'rates').doc('deposit').set({
          'tl': {'2025-01': .45, '2026-01': .40},
          'usd': {'2025-01': .03},
          'eur': {'2025-01': .02},
          'tlSeries': 'TP.TRY.MT02',
          'loaded': '2026-12-16',
        });
        st = Store(uid, db: db)
          ..syncWait = const Duration(milliseconds: 300)
          ..serverGet = (q) => q.get();
        st.start();
        await settleDown();
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await t.pumpWidget(
        StoreScope(
          store: st,
          child: MaterialApp(
            theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
            home: page(st),
          ),
        ),
      );
      await t.pumpAndSettle();
      return st;
    }

    Future<void> shot(WidgetTester t, String name) async {
      if (!shots) return;
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/cost-report/$name.png'),
      );
    }

    testWidgets('Finances opens on the report, car and total first', (t) async {
      await open(
        t,
        (_) => const VehiclePage(carId: 'p', section: VSection.finances),
      );
      expect(find.text('Report'), findsOneWidget);
      expect(find.text('Summary'), findsNothing);
      expect(find.text('€100,000'), findsOneWidget);
      expect(find.text('Car, bought 14.03.2025'), findsOneWidget);
      // With the 15,000 TL labour typed in a Work done (€300).
      expect(find.text('€105,540'), findsOneWidget);
      expect(find.text('Total paid so far'), findsOneWidget);
      expect(find.text('€5,540'), findsOneWidget);
      expect(find.text('BY YEAR'), findsOneWidget);
      expect(find.text('2026 BY MONTH'), findsOneWidget);
      // Deposit interest: TCMB monthly rates, in a EUR and a TL deposit.
      final dep = t.widget<Text>(find.byKey(const ValueKey('report-deposit')));
      expect(dep.data, contains('in a EUR deposit'));
      expect(dep.data, contains('in a TL deposit'));
      expect(
        find.textContaining('TCMB monthly deposit rates to'),
        findsOneWidget,
      );
      // The asking price stays below the report.
      expect(find.text('ASKING PRICE'), findsOneWidget);
      await shot(t, '1-report');

      await t.tap(find.widgetWithText(ChoiceChip, '2026').first);
      await t.pumpAndSettle();
      expect(find.text('Total paid'), findsNothing);
      expect(find.text('€3,540'), findsWidgets);
      await shot(t, '2-report-2026');
    });

    testWidgets('By system: systems, their costs, and Not sorted', (t) async {
      await open(
        t,
        (_) => const VehiclePage(carId: 'p', section: VSection.finances),
      );
      await t.ensureVisible(find.byKey(const ValueKey('report-systems')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('report-systems')));
      await t.pumpAndSettle();
      expect(find.text('Chassis'), findsOneWidget);
      expect(find.text('Engine'), findsOneWidget);
      expect(find.text('Body & exterior'), findsOneWidget);
      expect(find.text('€580'), findsOneWidget);
      expect(find.text('Not sorted yet'), findsOneWidget);
      expect(find.text('€2,960'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('system-Chassis')));
      await t.pumpAndSettle();
      expect(find.text('Bilstein B4 pair'), findsOneWidget);
      expect(find.textContaining('50% of'), findsOneWidget);
      await shot(t, '4-by-system');
      await t.tap(find.text('Maintenance'));
      await t.pumpAndSettle();
      expect(find.text('Engine'), findsNothing);
    });

    testWidgets('Per Work done lists jobs and what is in none', (t) async {
      await open(
        t,
        (st) => CarJobsReport(
          car: st.car('p')!,
          initial: const ReportPeriod.year('2026'),
        ),
      );
      expect(find.text('Front strut replacement'), findsOneWidget);
      expect(find.text('€1,300'), findsOneWidget);
      expect(find.text('Brake pads'), findsOneWidget);
      expect(find.text('€80'), findsOneWidget);
      expect(find.text('Not in any Work done yet'), findsOneWidget);
      await t.tap(find.text('Not in any Work done yet'));
      await t.pumpAndSettle();
      expect(find.text('Wax'), findsOneWidget);
      expect(find.textContaining('rest not in a job'), findsOneWidget);
      await shot(t, '3-per-work-done');
      await t.tap(find.text('Biggest first'));
      await t.pumpAndSettle();
      expect(
        t.getTopLeft(find.text('Front strut replacement')).dy <
            t.getTopLeft(find.text('Brake pads')).dy,
        isTrue,
      );
    });

    testWidgets('Projects and parts money: V8 apart, parts by state', (
      t,
    ) async {
      await open(
        t,
        (_) => const VehiclePage(carId: 'p', section: VSection.finances),
        extra: [_v8],
      );
      await t.ensureVisible(find.byKey(const ValueKey('report-parts')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('report-parts')));
      await t.pumpAndSettle();
      expect(find.textContaining('V8 project'), findsOneWidget);
      expect(find.text('V8: BIGGEST COSTS'), findsOneWidget);
      expect(find.text('Toploader gearbox'), findsOneWidget);
      expect(find.text('PARTS MONEY'), findsOneWidget);
      expect(find.textContaining('Fitted on the car · 2 pieces'), findsOne);
      expect(find.textContaining('In hand, not fitted · 1 piece'), findsOne);
      expect(find.text('Bilstein B4'), findsOneWidget);
      expect(find.text('Brembo pads'), findsNothing);
      await t.tap(find.byKey(const ValueKey('parts-fitted')));
      await t.pumpAndSettle();
      expect(find.text('Brembo pads'), findsOneWidget);
      expect(find.text('Bilstein B4'), findsNWidgets(2));
      await shot(t, '5-projects-parts');
    });
  });
}
