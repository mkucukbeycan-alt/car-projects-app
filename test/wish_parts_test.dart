// Parts on wishlist items in the everyday view (owner 2026-12-20: "we
// cannot link parts in wishlist"). One search over parts in hand, ordered
// and on the shelf; the last line names a part still to buy. With SHOTS=1
// it writes screenshots:
// SHOTS=1 flutter test --update-goldens test/wish_parts_test.dart
import 'dart:io';

import 'package:carprojects/models.dart';
import 'package:carprojects/screens/notebook.dart' show WishEditor;
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'parts_first_test.dart' show loadFonts;
import 'stage3_test.dart' show carDoc, col, garage, settleDown;

final shots = Platform.environment['SHOTS'] == '1';

Future<void> shot(WidgetTester t, String name) async {
  if (!shots) return;
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('shots/wish_parts/$name.png'),
  );
}

Future<Store> setUp(WidgetTester t) async {
  t.view.physicalSize = const Size(1236, 2700);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  if (shots) await t.runAsync(loadFonts);
  late Store st;
  await t.runAsync(() async {
    final (db, s) = await garage();
    st = s;
    await col(
      db,
      'shelf',
    ).doc('primer').set({'name': 'Epoxy primer', 'kind': 'Consumable'});
    await carDoc(db, 'm').collection('wish').doc('lights').set({
      'title': 'Fog lights',
      'need': 'must',
      'status': 'Open',
      'ord': 1,
    });
    await st.setShowAll(false);
    await settleDown();
  });
  return st;
}

Future<void> open(WidgetTester t, Store st, Widget page) async {
  final nav = GlobalKey<NavigatorState>();
  await t.pumpWidget(
    StoreScope(
      store: st,
      child: MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
        debugShowCheckedModeBanner: false,
        navigatorKey: nav,
        builder: (c, child) => StoreScope(store: st, child: child!),
        home: const Scaffold(body: SizedBox()),
      ),
    ),
  );
  nav.currentState!.push(
    MaterialPageRoute(builder: (_) => Scaffold(body: page)),
  );
  await t.pumpAndSettle();
}

WishItem wish(Store st) => st.wishOf('m').singleWhere((w) => w.id == 'lights');

Future<void> link(WidgetTester t) async {
  final add = find.byKey(const ValueKey('uses-add'));
  await t.scrollUntilVisible(
    add,
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await t.pumpAndSettle();
  await t.tap(add);
  await t.pumpAndSettle();
}

Future<void> done(WidgetTester t) async {
  await t.tap(find.byKey(const ValueKey('uses-done')));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('everyday view: link a part in hand, a shelf item and a '
      'part to buy', (t) async {
    final st = await setUp(t);
    expect(st.showAll, isFalse);
    await open(t, st, WishEditor(car: st.car('m')!, item: wish(st)));
    expect(find.textContaining('Nothing here yet'), findsOneWidget);

    // A part in hand, found by searching.
    await link(t);
    await shot(t, '1-search');
    await t.enterText(find.byType(TextField).last, 'fog');
    await t.pumpAndSettle();
    await t.tap(find.text('LED fog light × 2'));
    await t.pumpAndSettle();
    await done(t);

    // A shelf item.
    await link(t);
    await t.enterText(find.byType(TextField).last, 'primer');
    await t.pumpAndSettle();
    await t.tap(find.text('Epoxy primer'));
    await t.pumpAndSettle();
    await done(t);

    // A part still to buy.
    await link(t);
    await t.enterText(find.byType(TextField).last, 'Fog light relay');
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Add “Fog light relay”'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('new-use-add')));
    await t.pumpAndSettle();
    expect(find.textContaining('In hand · 2 pieces'), findsOneWidget);
    expect(find.text('Still to buy'), findsOneWidget);
    expect(find.textContaining('Nothing here yet'), findsNothing);
    await shot(t, '2-linked');

    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    await t.runAsync(settleDown);
    final n = wish(st).needs;
    expect(n.map((x) => x.name), [
      'LED fog light',
      'Epoxy primer',
      'Fog light relay',
    ]);
    expect(n[0].items.toSet(), {'fog1', 'fog2'});
    expect(n[1].shelf, 'primer');
    expect(n[2].items, isEmpty);
  });

  testWidgets('pieces already linked to the item are not offered again', (
    t,
  ) async {
    final st = await setUp(t);
    await t.runAsync(() async {
      await st.wishRef('m').doc('lights').update({
        'needs': [
          {
            'k': 'n1',
            'name': 'LED fog light',
            'items': ['fog1'],
          },
        ],
      });
      await settleDown();
    });
    await open(t, st, WishEditor(car: st.car('m')!, item: wish(st)));
    await link(t);
    await t.enterText(find.byType(TextField).last, 'fog');
    await t.pumpAndSettle();
    expect(
      find.text('LED fog light'),
      findsOneWidget,
      reason: 'only fog2 is offered',
    );
  });
}
