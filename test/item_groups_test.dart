// v0.24.5 (owner, 2026-12-08): identical pieces (same purchase, name, part
// number, brand) show as one line with a count; each piece keeps its own
// record. Taking one never asks which.
import 'package:carprojects/inventory.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/screens/inventory.dart';
import 'package:carprojects/store.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'parts_first_test.dart' show loadFonts, shots;

Future<void> settleDown() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Map<String, dynamic> clip([String state = 'In stock']) => {
  'name': 'Trim clip',
  'partNo': 'N 909 486 01',
  'state': state,
  'costCar': 'p',
  'cost': 'c1',
};

void main() {
  test('groups by name, part number and brand, across purchases', () {
    final items = [
      for (var n = 0; n < 9; n++) Item('a$n', clip()),
      Item('b', {...clip(), 'name': 'trim clip '}), // same, other spelling
      Item('c', {...clip(), 'partNo': 'other'}),
      // Same part bought again later: still the same line (v0.31.2).
      Item('d', {...clip(), 'cost': 'c2'}),
      Item('e', {...clip(), 'brand': 'Febi'}),
    ];
    final g = groupItems(items);
    expect(g.map((x) => x.length), [11, 1, 1]);
    expect(
      groupCounts([...g.first.take(9), Item('f', clip('Fitted'))]),
      '9 in stock · 1 fitted',
    );
  });

  testWidgets('ten clips are one line; changing one leaves nine', (t) async {
    t.view.physicalSize = const Size(1236, 2700);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final db = FakeFirebaseFirestore();
    late Store st;
    await t.runAsync(() async {
      await db.doc('users/u/garage/p').set({'name': '997', 'ord': 1});
      for (var n = 0; n < 10; n++) {
        await db.doc('users/u/inventory/i$n').set(clip());
      }
      st = Store('u', db: db)
        ..syncWait = const Duration(milliseconds: 300)
        ..serverGet = (q) => q.get();
      st.start();
      await settleDown();
    });
    await t.pumpWidget(
      MaterialApp(
        home: StoreScope(
          store: st,
          child: const Scaffold(body: InventoryTab()),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Trim clip × 10'), findsOneWidget);
    expect(find.text('Trim clip'), findsNothing);
    await t.tap(find.text('Trim clip × 10'));
    await t.pumpAndSettle();
    expect(find.text('10 in stock'), findsOneWidget);
    await t.tap(find.text('Change 1…'));
    await t.pumpAndSettle();
    await t.tap(find.text('Scrapped'));
    await t.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await settleDown();
    });
    await t.pumpAndSettle();
    expect(find.text('9 in stock · 1 scrapped'), findsOneWidget);
    final states = [
      for (final d in (await t.runAsync(
        () => db.collection('users/u/inventory').get(),
      ))!.docs)
        d.data()['state'],
    ];
    expect(states.where((s) => s == 'Scrapped'), hasLength(1));
  });

  // v0.31.1 (owner 2026-12-15): Make parts names pieces "<name> #n"; the
  // number must not split a group, and numbers sort by value.
  test('the "#n" of Make parts does not split a group', () {
    expect(
      pieceBase('Door panel clips (Mustang II) #40'),
      'Door panel clips (Mustang II)',
    );
    expect(pieceBase('Bulb H4'), 'Bulb H4');
    final items = [
      for (final n in [40, 5, 49, 50, 1])
        Item('c$n', {...clip(), 'name': 'Door clip #$n'}),
      Item('o', {...clip(), 'name': 'Door clip #2', 'partNo': 'X'}),
    ];
    final g = groupItems(items);
    expect(g.map((x) => x.length), [5, 1]);
    expect(groupName(g.first), 'Door clip');
    expect(groupName(g.last), 'Door clip #2');
    expect(g.first.map((i) => i.name), [
      'Door clip #1',
      'Door clip #5',
      'Door clip #40',
      'Door clip #49',
      'Door clip #50',
    ]);
    final names = ['x #49', 'x #5', 'x #50', 'X #10']..sort(naturalCompare);
    expect(names, ['x #5', 'X #10', 'x #49', 'x #50']);
  });

  testWidgets('car Spares: 50 numbered clips are one line, opened in order', (
    t,
  ) async {
    if (shots) await t.runAsync(loadFonts);
    t.view.physicalSize = const Size(1236, 2700);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final db = FakeFirebaseFirestore();
    late Store st;
    late Car car;
    await t.runAsync(() async {
      await db.doc('users/u/garage/m').set({'name': 'Mustang II', 'ord': 1});
      for (var n = 1; n <= 50; n++) {
        await db.doc('users/u/inventory/d$n').set({
          'name': 'Door panel clips (Mustang II) #$n',
          // 2 fitted to the car, 1 scrapped: not counted as spares.
          'state': n == 7 || n == 8
              ? 'Fitted'
              : (n == 9 ? 'Scrapped' : 'In stock'),
          if (n == 7 || n == 8) 'carId': 'm',
          'costCar': 'm',
          'cost': 'p1',
          'src': 'purchase',
        });
      }
      st = Store('u', db: db)
        ..syncWait = const Duration(milliseconds: 300)
        ..serverGet = (q) => q.get();
      st.start();
      await settleDown();
      car = st.cars.firstWhere((c) => c.id == 'm');
    });
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: StoreScope(
          store: st,
          child: Scaffold(body: CarPartsView(car: car)),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('On the car (2)'), findsOneWidget);
    await t.tap(find.text('Spares (47)'));
    await t.pumpAndSettle();
    expect(find.text('Door panel clips (Mustang II) × 47'), findsOneWidget);
    expect(find.text('Door panel clips (Mustang II) #40'), findsNothing);
    if (shots) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/spares/1-spares-grouped.png'),
      );
    }
    await t.tap(find.text('Door panel clips (Mustang II) × 47'));
    await t.pumpAndSettle();
    expect(find.text('47 in stock · 2 fitted · 1 scrapped'), findsOneWidget);
    if (shots) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/spares/2-group-opened.png'),
      );
    }
    final shown = [
      for (final w in t.widgetList<Text>(find.textContaining('#')))
        w.data ?? '',
    ];
    expect(shown.take(3), [
      'Door panel clips (Mustang II) #1',
      'Door panel clips (Mustang II) #2',
      'Door panel clips (Mustang II) #3',
    ]);
  });

  testWidgets('same part bought twice is one line "from 2 purchases"', (
    t,
  ) async {
    final db = FakeFirebaseFirestore();
    late Store st;
    late Car car;
    await t.runAsync(() async {
      await db.doc('users/u/garage/m').set({'name': 'Mustang II', 'ord': 1});
      for (final (id, cost) in [('a', 'p1'), ('b', 'p2')]) {
        await db.doc('users/u/inventory/$id').set({
          'name': 'Spark Plug Wire Dividers (M-12297-B4)',
          'state': 'In stock',
          'carId': 'm',
          'costCar': 'm',
          'cost': cost,
        });
      }
      st = Store('u', db: db)
        ..syncWait = const Duration(milliseconds: 300)
        ..serverGet = (q) => q.get();
      st.start();
      await settleDown();
      car = st.cars.firstWhere((c) => c.id == 'm');
    });
    await t.pumpWidget(
      MaterialApp(
        home: StoreScope(
          store: st,
          child: Scaffold(body: CarPartsView(car: car)),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Spares (2)'));
    await t.pumpAndSettle();
    expect(
      find.text('Spark Plug Wire Dividers (M-12297-B4) × 2'),
      findsOneWidget,
    );
    expect(find.textContaining('from 2 purchases'), findsOneWidget);
  });
}
