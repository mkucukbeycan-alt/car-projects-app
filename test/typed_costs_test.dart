// Amounts typed straight into Work done count in the car's costs (owner
// 2026-12-22, Mercedes "Annual maintenance": 15,100 TL in Work done, $0 in
// Costs & budget), and count once. With SHOTS=1 it writes screenshots:
// SHOTS=1 flutter test --update-goldens test/typed_costs_test.dart
import 'package:carprojects/calc.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/report.dart';
import 'package:carprojects/screens/jobs.dart' show JobEditor;
import 'package:carprojects/screens/vehicle.dart';
import 'package:carprojects/store.dart';
import 'package:carprojects/typed_costs.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_money/garage_money.dart';
import 'package:material_ui/material_ui.dart';

import 'parts_first_test.dart' show loadFonts, shots;
import 'stage3_test.dart' show carDoc, col, settleDown, uid;

Map<String, dynamic> line(String item, num v, {String? cost}) => {
  'item': item,
  'tutar': v,
  'pb': 'TL',
  if (cost != null) 'costIds': [cost],
};

final annual = {
  'title': 'Annual maintenance',
  'tarih': '2026-12-22',
  'km': 119096,
  'type': 'maintenance',
  'lines': [
    line('Change engine oil Shell 6lt', 5100),
    line('Oil filter', 1100),
    line('Air filter', 2600),
    line('Cabin air filter kit', 2800),
    line('Labor', 3500),
  ],
};

Cost cost(String id, num v, String day, {String pb = 'TL'}) =>
    Cost(id, {'item': 'Bill $id', 'tutar': v, 'pb': pb, 'tarih': day});

double tlOf(TypedCosts t) => t.counted.fold(0.0, (a, c) => a + c.tutar!);

void main() {
  group('typedCostsOf', () {
    test('a saved Work done with typed amounts counts as it is', () {
      final t = typedCostsOf([Job('a', annual)], const []);
      expect(t.counted.length, 5);
      expect(tlOf(t), 15100);
      expect(t.counted.every((c) => c.type == CostType.maintenance), isTrue);
      // The report and Work done agree.
      final car = Car('m', {'currency': 'USD'});
      final m = Money(const [
        Rate('2026-12-22', 51.0, 60.0),
      ], today: '2026-12-22');
      final r = carReport(car, t.counted, m, const ReportPeriod.all());
      expect(
        r.sinceValue,
        closeTo(jobTotal(Job('a', annual), car, const [], m), 1e-6),
      );
      expect(r.maint.n, 5);
    });

    test('a line linked to a cost, or carrying a part, is not added', () {
      final j = Job('a', {
        ...annual,
        'lines': [
          line('Oil', 5100, cost: 'c1'),
          {...line('Filter', 1100), 'part': 'p1'},
          line('Labor', 3500),
        ],
      });
      final t = typedCostsOf([j], [cost('c1', 5100, '2026-12-22')]);
      expect(t.counted.single.item, 'Labor');
      expect(t.same, isEmpty);
    });

    test('the same payment also in Costs counts once, either way round', () {
      for (final day in ['2026-12-19', '2026-12-25']) {
        final t = typedCostsOf([Job('a', annual)], [cost('c', 3500, day)]);
        expect(tlOf(t), 11600, reason: day);
        expect(t.same.single.$1.item, 'Labor');
      }
      // One bill for the whole job.
      final t = typedCostsOf(
        [Job('a', annual)],
        [cost('c', 15100, '2026-12-22')],
      );
      expect(t.counted, isEmpty);
      expect(t.same.length, 5);
    });

    test('another day, currency or an already used cost is not the same', () {
      for (final c in [
        cost('c', 3500, '2026-11-20'),
        cost('c', 3500, '2027-01-20'),
        cost('c', 3500, '2026-12-22', pb: 'EUR'),
      ]) {
        expect(tlOf(typedCostsOf([Job('a', annual)], [c])), 15100);
      }
      final other = Job('b', {
        'tarih': '2026-12-22',
        'lines': [line('Wash', 3500, cost: 'c')],
      });
      final t = typedCostsOf(
        [Job('a', annual), other],
        [cost('c', 3500, '2026-12-22')],
      );
      expect(tlOf(t), 15100);
    });

    test('one cost stands for one line only', () {
      final j = Job('a', {
        ...annual,
        'lines': [line('Disc L', 900), line('Disc R', 900), line('Oil', 100)],
      });
      final t = typedCostsOf([j], [cost('c', 900, '2026-12-22')]);
      expect(tlOf(t), 1000);
    });

    test('Excel lines are not added; lines typed next to them are', () {
      final xl = [line('Oil', 5000), line('Labour', 2000)];
      // An old import without its Excel copy: all left out.
      expect(
        typedCostsOf([
          Job('a', {...annual, 'src': 'xlsx'}),
        ], const []).counted,
        isEmpty,
      );
      final j = Job('a', {
        ...annual,
        'src': 'xlsx',
        'xl': {'lines': xl},
        // Oil repriced and Labour renamed in the app.
        'lines': [line('Oil', 5200), line('Work', 2000), line('Wiper', 700)],
      });
      expect(typedCostsOf([j], const []).counted.single.item, 'Wiper');
      // An Excel job merged into a hand-written one.
      final m = Job('b', {
        ...annual,
        'lines': [...xl, line('Wiper', 700)],
        'mergedFrom': [
          {'id': 'x', 'src': 'xlsx', 'lines': xl},
        ],
      });
      expect(typedCostsOf([m], const []).counted.single.item, 'Wiper');
    });

    test('by system: a typed amount follows its Work done', () {
      final j = Job('a', {
        ...annual,
        'parts': [
          {'e': 'p1', 'act': 'fitted', 'slot': 'oil'},
        ],
      });
      final t = typedCostsOf([j], const []);
      final s = costSystems(
        Car('m', {}),
        t.counted,
        [j],
        [
          BuildItem('oil', {'name': 'Oil filter', 'system': 'Engine'}),
        ],
        const [],
      );
      expect(s[t.counted.first.id], {'Engine': 1.0});
    });
  });

  testWidgets('Costs & budget shows the money typed in Work done', (t) async {
    t.view.physicalSize = const Size(1236, 2700);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    if (shots) await t.runAsync(loadFonts);
    late Store st;
    await t.runAsync(() async {
      final db = FakeFirebaseFirestore();
      await carDoc(db, 'm').set({'name': 'Mercedes-Benz E200d'});
      // Already saved before this version; nothing is retyped.
      await carDoc(db, 'm').collection('jobs').doc('a').set(annual);
      await db.collection('users').doc(uid).collection('meta').doc('kur').set({
        'rows': [
          {'d': '2026-12-22', 'u': 51.0, 'e': 60.0},
        ],
      });
      await col(db, 'garageSettings').doc('main').set({'showAll': false});
      st = Store(uid, db: db)
        ..syncWait = const Duration(milliseconds: 300)
        ..serverGet = (q) => q.get();
      st.start();
      await settleDown();
    });
    Future<void> shot(String name) async {
      if (!shots) return;
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/typed_costs/$name.png'),
      );
    }

    await t.pumpWidget(
      StoreScope(
        store: st,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
          builder: (c, child) => StoreScope(store: st, child: child!),
          home: const VehiclePage(carId: 'm', section: VSection.finances),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Costs (5)'), findsOneWidget);
    // 15,100 TL at 51: spent, and maintenance.
    expect(find.text(r'$296'), findsWidgets);
    await shot('1-report');
    await t.tap(find.text('Costs (5)'));
    await t.pumpAndSettle();
    expect(find.textContaining('from Work done'), findsAtLeast(4));
    await shot('2-costs');
    await t.tap(find.text('Oil filter'));
    await t.pumpAndSettle();
    expect(find.byType(JobEditor), findsOneWidget);
  });
}
