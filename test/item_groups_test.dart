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
  test('groups by purchase, name, part number and brand', () {
    final items = [
      for (var n = 0; n < 9; n++) Item('a$n', clip()),
      Item('b', {...clip(), 'name': 'trim clip '}), // same, other spelling
      Item('c', {...clip(), 'partNo': 'other'}),
      Item('d', {...clip(), 'cost': 'c2'}),
    ];
    final g = groupItems(items);
    expect(g.map((x) => x.length), [10, 1, 1]);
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
}
