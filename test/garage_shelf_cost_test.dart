// v0.24.3 (owner, 2026-12-08): a shelf item bought for the garage itself
// links to a garage cost (costCar '@garage'), so the purchase is counted
// once in the garage costs and not on any car's ledger.
import 'package:carprojects/integrity.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/protect.dart';
import 'package:carprojects/screens/workshop.dart';
import 'package:carprojects/store.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> settleDown() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('a garage purchase link is not an Excel link to guard', () {
    expect(
      outgoingLinks('shelf', '', {'costCar': garageLedger, 'cost': 'g1'}),
      isEmpty,
    );
    expect(
      outgoingLinks('shelf', '', {'costCar': 'p', 'cost': 'c1'}),
      isNotEmpty,
    );
    expect(
      ShelfItem('s', {'costCar': garageLedger, 'cost': 'g1'}).garageBought,
      isTrue,
    );
    expect(
      ShelfItem('s', {'costCar': 'p', 'cost': 'c1'}).garageBought,
      isFalse,
    );
  });

  test('a shelf item whose garage cost is gone shows in Data checks', () async {
    final db = FakeFirebaseFirestore();
    final u = db.collection('users').doc('u');
    await u.collection('gcosts').doc('g1').set({
      'item': 'Wax',
      'kind': 'Consumables',
      'tutar': 450.0,
      'pb': 'TL',
      'tarih': '2026-12-01',
    });
    await u.collection('shelf').doc('a').set({
      'name': 'Wax',
      'costCar': garageLedger,
      'cost': 'g1',
    });
    await u.collection('shelf').doc('b').set({
      'name': 'Polish',
      'costCar': garageLedger,
      'cost': 'gone',
    });
    final st = Store('u', db: db)..start();
    await settleDown();
    final broken = brokenLinks(st);
    expect(broken.map((b) => b.from), ['Shelf: Polish']);
  });

  testWidgets('a garage cost put on the shelf links the shelf item', (t) async {
    t.view.physicalSize = const Size(1236, 2700);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final db = FakeFirebaseFirestore();
    final st = Store('u', db: db)..start();
    await t.pumpWidget(
      MaterialApp(
        home: StoreScope(store: st, child: const GarageCostEditor()),
      ),
    );
    await t.pumpAndSettle();
    await t.enterText(
      find.widgetWithText(TextField, 'Description (optional)'),
      'Meguiar\'s Quik Wax',
    );
    await t.enterText(find.widgetWithText(TextField, 'Amount'), '450');
    await t.tap(find.text('Put it on the shelf'));
    await t.pump();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.text('Add to shelf'), findsOneWidget);
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    final g = await db.collection('users/u/gcosts').get();
    final s = await db.collection('users/u/shelf').get();
    expect(g.docs, hasLength(1));
    expect(s.docs, hasLength(1));
    expect(s.docs.single.data()['costCar'], garageLedger);
    expect(s.docs.single.data()['cost'], g.docs.single.id);
    expect(s.docs.single.data()['name'], 'Meguiar\'s Quik Wax');
  });
}
