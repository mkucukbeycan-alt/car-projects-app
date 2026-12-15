// Owner 2026-12-15: the Porsche headlight removal tool was recorded both
// as a part and as a shelf tool from one purchase. The parts tab lists
// such pairs; the owner keeps one. Moving between the two refuses to make
// a second record.
import 'package:carprojects/inventory.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/screens/inventory.dart';
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'stage3_test.dart' show carDoc, col, garage, settleDown;

const tool = 'Porsche Headlight Removal Tool';

void main() {
  test('pairs by purchase', () {
    final items = [
      Item('i', {'name': tool, 'costCar': 'p', 'cost': 'buy'}),
      Item('j', {'name': 'Other', 'costCar': 'p', 'cost': 'x'}),
    ];
    final shelf = [
      ShelfItem('s', {
        'name': '$tool (99957107702)',
        'costCar': 'p',
        'cost': 'buy',
      }),
      ShelfItem('t', {'name': 'Wax', 'costCar': 'p', 'cost': 'y'}),
    ];
    final tw = partShelfTwins(items, shelf);
    expect(tw.map((p) => '${p.$1.id}${p.$2.id}'), ['is']);
  });

  testWidgets('keep the part: shelf copy goes, moves refuse', (t) async {
    t.view.physicalSize = const Size(1236, 3600);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    late Store st;
    late dynamic db;
    await t.runAsync(() async {
      final (d, s) = await garage();
      db = d;
      st = s;
      await carDoc(db, 'p').collection('costs').doc('buy').set({
        'item': '$tool (99957107702)',
        'tutar': 55.37,
        'pb': 'USD',
        'tarih': '2026-09-02',
      });
      await col(db, 'inventory').doc('part').set({
        'name': tool,
        'state': 'In stock',
        'carId': 'p',
        'costCar': 'p',
        'cost': 'buy',
      });
      await col(db, 'shelf').doc('tool').set({
        'name': '$tool (99957107702)',
        'kind': 'Tool',
        'costCar': 'p',
        'cost': 'buy',
      });
      await settleDown();
    });
    expect(
      await st.moveShelfToParts(st.shelf.firstWhere((x) => x.id == 'tool')),
      contains('already a part'),
    );
    expect(
      await st.moveItemToShelf(st.item('part')!),
      contains('already on the shelf'),
    );
    await t.pumpWidget(
      MaterialApp(
        builder: (c, child) => StoreScope(store: st, child: child!),
        home: const Scaffold(body: InventoryTab()),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(
      find.textContaining('Recorded twice: as a part and on the shelf'),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Keep the part'));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete'));
    await t.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await settleDown();
    });
    await t.pumpAndSettle();
    final sh = (await t.runAsync(() => col(db, 'shelf').doc('tool').get()))!;
    expect(sh.exists, isFalse);
    expect(st.item('part'), isNotNull);
    expect(find.text('Nothing recorded twice.'), findsOneWidget);
  });

  testWidgets("the car's Parts & spares shows the pair on every tab", (
    t,
  ) async {
    t.view.physicalSize = const Size(1236, 3600);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    late Store st;
    await t.runAsync(() async {
      final (db, s) = await garage();
      st = s;
      await col(db, 'inventory').doc('part').set({
        'name': tool,
        'state': 'In stock',
        'carId': 'p',
        'costCar': 'p',
        'cost': 'buy',
      });
      await col(db, 'shelf').doc('tool').set({
        'name': tool,
        'kind': 'Tool',
        'costCar': 'p',
        'cost': 'buy',
      });
      await settleDown();
    });
    final car = st.cars.firstWhere((c) => c.id == 'p');
    await t.pumpWidget(
      MaterialApp(
        builder: (c, child) => StoreScope(store: st, child: child!),
        home: Scaffold(body: CarPartsView(car: car)),
      ),
    );
    await t.pumpAndSettle();
    final card = find.textContaining(
      'Recorded twice: as a part and on the shelf',
    );
    expect(card, findsOneWidget);
    await t.tap(find.textContaining('Shelf ('));
    await t.pumpAndSettle();
    expect(card, findsOneWidget);
  });
}
