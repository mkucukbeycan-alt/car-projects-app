// Owner 2026-12-15: the old spare parts list kept offering Dansk AOS,
// Genuine Porsche AOS and the Wahler thermostat although he had recorded
// them by hand. "Already there" matches an entry to a part; the search
// now filters the old list too.
import 'package:carprojects/inventory.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/screens/inventory.dart';
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'stage3_test.dart' show col, garage, settleDown;

void main() {
  test('a matched old entry is not offered again', () {
    final items = [
      Item('w', {'name': 'WAHLER Termostat 71C'}),
    ];
    expect(
      sparesNotCopied([
        SparePart('o1', {'name': 'Wahler low-temperature thermostat'}),
        SparePart('o2', {'name': 'Genuine Porsche AOS', 'copiedTo': 'w'}),
        SparePart('o3', {'name': 'Gone', 'copiedTo': 'deleted'}),
      ], items).map((p) => p.id),
      ['o1', 'o3'],
    );
  });

  Future<(dynamic, Store)> setUp(WidgetTester t, Widget page) async {
    t.view.physicalSize = const Size(1236, 3600);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    late Store st;
    late dynamic db;
    await t.runAsync(() async {
      final (d, s) = await garage();
      db = d;
      st = s;
      await col(db, 'parts').doc('old1').set({
        'name': 'Wahler low-temperature thermostat',
        'carId': 'p',
      });
      await col(db, 'inventory').doc('wah').set({
        'name': 'WAHLER Termostat 71C',
        'state': 'In stock',
        'carId': 'p',
      });
      await settleDown();
    });
    await t.pumpWidget(
      MaterialApp(
        builder: (c, child) => StoreScope(store: st, child: child!),
        home: Scaffold(body: page),
      ),
    );
    await t.pumpAndSettle();
    return (db, st);
  }

  testWidgets('Already there: pick the part, the entry is done', (t) async {
    final (db, st) = await setUp(t, const SpareCopyPage());
    expect(find.text('Wahler low-temperature thermostat'), findsOneWidget);
    await t.tap(find.text('Already there'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'wahler');
    await t.pumpAndSettle();
    await t.tap(find.text('WAHLER Termostat 71C'));
    await t.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await settleDown();
    });
    await t.pumpAndSettle();
    final d = (await t.runAsync(() => col(db, 'parts').doc('old1').get()))!;
    expect(d.data()!['copiedTo'], 'wah');
    expect(sparesNotCopied(st.parts, st.items), isEmpty);
    expect(find.text('Every spare part is in the inventory.'), findsOneWidget);
  });

  testWidgets('search filters the old list', (t) async {
    await setUp(t, const InventoryTab());
    expect(find.text('Wahler low-temperature thermostat'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'nan');
    await t.pumpAndSettle();
    expect(find.text('Wahler low-temperature thermostat'), findsNothing);
    await t.enterText(find.byType(TextField).first, 'wahler');
    await t.pumpAndSettle();
    expect(find.text('Wahler low-temperature thermostat'), findsOneWidget);
  });
}
