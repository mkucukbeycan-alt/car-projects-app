// Phase 3 (ADR-1): physical inventory.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:carprojects/calc.dart';
import 'package:carprojects/edit.dart';
import 'package:carprojects/integrity.dart';
import 'package:carprojects/inventory.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/screens/inventory.dart';
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_money/garage_money.dart';
import 'package:material_ui/material_ui.dart';

class _Db implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

final mega = Cost('x102', {
  'item': 'Mega fuse 175A x2',
  'tutar': 10.53,
  'pb': 'USD',
  'tarih': '2024-10-31',
  'type': 'restoration',
  'src': 'xlsx',
  'no': 102,
});

void main() {
  test('how many pieces a purchase names', () {
    expect(qtyFromText('Mega fuse 175A x2'), 2);
    expect(qtyFromText('4 adet bijon somunu'), 4);
    expect(qtyFromText('Set of 4 spark plugs'), 4);
    expect(qtyFromText('V8 engine mount'), 1);
    expect(qtyFromText('Fuse 175A'), 1);
    expect(nameWithoutQty('Mega fuse 175A x2'), 'Mega fuse 175A');
  });

  test('Mega fuse: two parts from one purchase, ledger unchanged', () {
    final costs = {
      'mustang': [mega],
    };
    final before = carTotals(
      Car('mustang', {}),
      costs['mustang']!,
      const [],
      Money(const []),
    );
    final rows = itemsFromPurchase(
      mega,
      'mustang',
      2,
      name: 'Mega fuse 175A',
      today: '2026-12-07',
    );
    expect(rows.map((r) => r['name']), [
      'Mega fuse 175A #1',
      'Mega fuse 175A #2',
    ]);
    expect(
      rows.every((r) => r['cost'] == 'x102' && r['costCar'] == 'mustang'),
      isTrue,
    );
    expect(rows.first['unitCost'], 5.27);
    // One fitted to the Mustang, one on the workshop shelf.
    final items = [
      Item('i1', {
        ...rows[0],
        'carId': 'mustang',
        'state': 'Fitted',
        'slot': 'b-fuse',
      }),
      Item('i2', {...rows[1], 'location': 'Workshop shelf B'}),
    ];
    expect(itemsByPurchase(items)[purchaseKey('mustang', 'x102')]!.length, 2);
    expect(unlinkedPurchases(costs, items), isEmpty);
    expect(unlinkedPurchases(costs, const []).single.$2.id, 'x102');
    // Items never feed the totals: same costs, same totals.
    final after = carTotals(
      Car('mustang', {}),
      costs['mustang']!,
      const [],
      Money(const []),
    );
    expect(after.all.usd, before.all.usd);
    expect(after.all.eur, before.all.eur);
  });

  test('not a part, the car purchase and linked purchases are left out', () {
    final costs = {
      'c': [
        Cost('a', {'item': 'Araç', 'tutar': 1, 'type': 'purchase'}),
        Cost('b', {'item': 'Shipping', 'tutar': 30, 'inv': 'none'}),
        Cost('c', {'item': 'Hose', 'tutar': 20}),
        Cost('d', {'item': 'Bolt', 'tutar': 2}),
      ],
    };
    final items = [
      Item('i', {'name': 'Bolt', 'costCar': 'c', 'cost': 'd'}),
    ];
    expect(unlinkedPurchases(costs, items).map((p) => p.$2.id), ['c']);
  });

  test('an item is never stock and fitted at once', () {
    for (final s in itemStates) {
      final i = Item('i', {'state': s});
      expect(i.inStock && i.fitted, isFalse, reason: s);
    }
    expect(Item('i', {'state': 'bogus'}).state, 'In stock');
  });

  test('old spare parts become items with the same id', () {
    final p = SparePart('sp1', {
      'name': 'Window motor',
      'partNo': '997.624.182.04',
      'carId': 'c1',
      'status': 'Set aside',
      'place': 'Shelf A',
      'note': 'Used, works.',
    });
    final m = spareToItem(p, '2026-12-07');
    expect(m['state'], 'In stock');
    expect(m['location'], 'Shelf A');
    expect(m['note'], 'Set aside for this car. Used, works.');
    expect(m['partNo'], '997.624.182.04');
    expect(sparesNotCopied([p], const []), [p]);
    expect(sparesNotCopied([p], [Item('sp1', m)]), isEmpty);
    expect(
      spareToItem(SparePart('x', {'status': 'Sold'}), '')['state'],
      'Sold',
    );
  });

  test('editors keep re-import keys and the inventory flag (Phase 2 fix)', () {
    final old = {
      'item': 'Hose',
      'src': 'xlsx',
      'srcKey': 'Harcamalar/No 7',
      'fp': 'x',
      'xl': {'item': 'Hose'},
      'inv': 'none',
      'no': 7,
    };
    final m = carryOver(old, {'item': 'Upper hose', 'src': null, 'note': ''});
    expect(m['item'], 'Upper hose');
    expect(m['src'], 'xlsx');
    expect(m['srcKey'], 'Harcamalar/No 7');
    expect(m['xl'], {'item': 'Hose'});
    expect(m['inv'], 'none');
    expect(m['no'], 7);
    expect(carryOver(null, {'item': 'New'}), {'item': 'New'});
  });

  Store store() {
    final st = Store('u', db: _Db());
    st.carsLoaded = true;
    st.cars = [
      Car('mustang', {'name': 'Mustang II'}),
    ];
    st.costs['mustang'] = [mega];
    st.build['mustang'] = [
      BuildItem('b-fuse', {
        'name': 'Alternator fuse',
        'items': ['i1', 'gone'],
      }),
    ];
    st.items = [
      Item('i1', {
        'name': 'Mega fuse 175A #1',
        'carId': 'mustang',
        'state': 'Fitted',
        'slot': 'b-fuse',
        'costCar': 'mustang',
        'cost': 'x102',
      }),
      Item('i2', {
        'name': 'Mega fuse 175A #2',
        'location': 'Workshop shelf B',
        'costCar': 'mustang',
        'cost': 'x999',
      }),
    ];
    return st;
  }

  test('reference checker covers parts, positions and purchases', () {
    expect(brokenLinks(store()).map((b) => b.link), [
      'item gone',
      'purchase x999',
    ]);
  });

  testWidgets('parts tab: by state, with the unlinked purchases card', (
    t,
  ) async {
    final st = store();
    t.view.physicalSize = const Size(1200, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      StoreScope(
        store: st,
        child: const MaterialApp(home: Scaffold(body: InventoryTab())),
      ),
    );
    expect(find.text('FITTED (1)'), findsOneWidget);
    expect(find.text('IN STOCK (1)'), findsOneWidget);
    expect(find.textContaining('Mustang II · Alternator fuse'), findsOneWidget);
    expect(find.text('Purchases not linked to a part (0)'), findsOneWidget);
    await t.tap(find.text('Mega fuse 175A #1'));
    await t.pumpAndSettle();
    expect(find.textContaining('a share, not added to totals'), findsNothing);
    expect(find.text('Take off'), findsOneWidget);
    expect(find.text('Mega fuse 175A x2'), findsOneWidget);
  });
}
