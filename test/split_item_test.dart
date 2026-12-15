// Split a part into pieces (owner 2026-12-15): a "Door handle, pair" made
// from one purchase becomes LH + RH; LH can then be fitted, RH stays in
// stock. The record keeps its id and history; the price share is divided.

import 'package:carprojects/models.dart';
import 'package:carprojects/part_history.dart';
import 'package:carprojects/screens/inventory.dart' show ItemPage;
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'parts_first_test.dart' show loadFonts, shots;
import 'stage3_test.dart' show carDoc, col, garage, settleDown;

void main() {
  test('names, shares and rows', () {
    expect(splitNames('Door handle, pair', 2), [
      'Door handle LH',
      'Door handle RH',
    ]);
    expect(splitNames('Wiper blade', 3), [
      'Wiper blade #1',
      'Wiper blade #2',
      'Wiper blade #3',
    ]);
    expect(splitShares(100.01, 2), [50.0, 50.01]);
    expect(splitShares(10, 3), [3.33, 3.33, 3.34]);
    expect(splitShares(null, 2), [null, null]);

    final pair = Item('h', {
      'name': 'Door handle, pair',
      'state': 'In stock',
      'costCar': 'm',
      'cost': 'buy',
      'unitCost': 80.0,
      'pb': 'USD',
      'createdAt': '2026-11-01',
    });
    final rows = splitRows(pair, [
      'Door handle LH',
      'Door handle RH',
    ], date: '2026-12-15');
    expect(rows.map((r) => r['name']), ['Door handle LH', 'Door handle RH']);
    expect(rows.map((r) => r['unitCost']), [40.0, 40.0]);
    expect(rows.every((r) => r['cost'] == 'buy'), isTrue);
    // The kept record gets a baseline first, then the split event.
    expect((rows.first['history'] as List).map((e) => e['act']), [
      'baseline',
      'split',
    ]);
    expect(
      currentState(rows.first['history'] as List<Map<String, dynamic>>)
          .state
          ?.state,
      'In stock',
    );

    expect(
      whyNotSplit(Item('f', {'name': 'x', 'state': 'Fitted'})),
      isNotEmpty,
    );
    expect(
      whyNotSplit(Item('a', {'name': 'x', 'state': 'In stock', 'alloc': 'j'})),
      isNotEmpty,
    );
  });

  testWidgets('part page: split the pair, LH and RH from one purchase', (
    t,
  ) async {
    if (shots) await t.runAsync(loadFonts);
    t.view.physicalSize = const Size(1236, 3600);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    late Store st;
    late dynamic db;
    await t.runAsync(() async {
      final (d, s) = await garage();
      db = d;
      st = s;
      await carDoc(db, 'm').collection('costs').doc('handles').set({
        'item': 'Door handle, pair',
        'tutar': 79.99,
        'pb': 'USD',
        'tarih': '2026-11-01',
        'inv': 'parts',
      });
      await col(db, 'inventory').doc('pair').set({
        'name': 'Door handle, pair',
        'partNo': 'D5ZZ-6522404',
        'state': 'In stock',
        'carId': 'm',
        'costCar': 'm',
        'cost': 'handles',
        'unitCost': 79.99,
        'pb': 'USD',
        'createdAt': '2026-11-01',
      });
      await settleDown();
    });
    final pair = st.item('pair')!;
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        builder: (c, child) => StoreScope(store: st, child: child!),
        home: Builder(
          builder: (c) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(
                  c,
                ).push(MaterialPageRoute(builder: (_) => ItemPage(item: pair))),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Split into pieces…'));
    await t.pumpAndSettle();
    await t.tap(find.text('Split into pieces…'));
    await t.pumpAndSettle();
    expect(find.text('Split Door handle, pair'), findsOneWidget);
    expect(find.text('Door handle LH'), findsOneWidget);
    expect(find.text('Door handle RH'), findsOneWidget);
    expect(find.textContaining('39.99'), findsOneWidget);
    expect(find.textContaining('share '), findsNWidgets(2));
    if (shots) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/split/1-split-dialog.png'),
      );
    }
    await t.tap(find.text('Split into 2'));
    await t.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await settleDown();
    });
    await t.pumpAndSettle();

    final docs = (await t.runAsync(
      () => col(db, 'inventory').where('cost', isEqualTo: 'handles').get(),
    ))!.docs;
    final byName = {for (final d in docs) d.data()['name']: d};
    expect(byName.keys.toSet(), {'Door handle LH', 'Door handle RH'});
    // LH is the old record (same id, history kept); RH is new.
    expect(byName['Door handle LH']!.id, 'pair');
    expect(byName['Door handle RH']!.id, isNot('pair'));
    final shares = [
      for (final d in docs) (d.data()['unitCost'] as num).toDouble(),
    ];
    expect(shares.reduce((a, b) => a + b), closeTo(79.99, 0.001));
    for (final d in docs) {
      expect(d.data()['partNo'], 'D5ZZ-6522404');
      expect(d.data()['state'], 'In stock');
      expect(d.data()['carId'], 'm');
      expect(
        (d.data()['history'] as List).last['note'],
        'Split from Door handle, pair into Door handle LH, Door handle RH',
      );
    }
  });
}
