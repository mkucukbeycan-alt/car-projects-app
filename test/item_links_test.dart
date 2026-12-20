// Linking a spare from its own page, and the "Not linked anywhere"
// filter (owner 2026-12-20: "Is there a way to link physical parts to part
// or works while inside the parts list reached from spares? … Also filter
// parts which are not linked anywhere"). With SHOTS=1 it writes
// screenshots:
// SHOTS=1 flutter test --update-goldens test/item_links_test.dart
import 'dart:io';

import 'package:carprojects/inventory.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/screens/inventory.dart';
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
    matchesGoldenFile('shots/item_links/$name.png'),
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
    // A spare V8 driveshaft line, off the car.
    await carDoc(db, 'p').collection('build').doc('shaft').set({
      'unit': 'Driveline',
      'name': 'Driveshaft',
      'place': 'Off the car',
    });
    await carDoc(db, 'p').collection('wish').doc('lights').set({
      'title': 'Fog lights',
      'need': 'must',
      'status': 'Open',
      'ord': 1,
    });
    // A part on the shelf of the old list: in a Work done already.
    await col(db, 'inventory').doc('pump').set({
      'name': 'Water pump',
      'state': 'Removed',
      'carId': 'p',
      'createdAt': '2026-01-01',
    });
    await carDoc(db, 'p').collection('jobs').doc('j1').set({
      'tarih': '2026-03-01',
      'title': 'Water pump replaced',
      'type': 'maintenance',
      'lines': [],
      'parts': [
        {'e': 'p1', 'act': 'removed', 'item': 'pump', 'fate': 'kept'},
      ],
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
  nav.currentState!.push(MaterialPageRoute(builder: (_) => page));
  await t.pumpAndSettle();
}

Future<void> tapKey(WidgetTester t, String key) async {
  await t.scrollUntilVisible(
    find.byKey(ValueKey(key)),
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await t.pumpAndSettle();
  await t.tap(find.byKey(ValueKey(key)));
  await t.pumpAndSettle();
}

List<String> free(Store st) => [
  for (final i in unlinkedItems(
    st.items,
    build: st.build,
    jobs: st.jobs,
    wish: st.wish,
  ))
    i.id,
];

void main() {
  testWidgets('links: part line, Work done, wishlist; fitted and gone parts '
      'are not "not linked"', (t) async {
    final st = await setUp(t);
    expect(free(st), containsAll(['fog1', 'fog2', 'clip0']));
    expect(free(st), isNot(contains('pump')), reason: 'in a Work done');
    final l = linksOf(
      st.item('pump')!,
      build: st.build,
      jobs: st.jobs,
      wish: st.wish,
    );
    expect(l.jobs.single.$2.id, 'j1');
    expect(l.none, isFalse);
  });

  testWidgets('link a spare to an off-car part line from its page', (t) async {
    final st = await setUp(t);
    await open(t, st, ItemPage(item: st.item('fog1')));
    await t.scrollUntilVisible(
      find.byKey(const ValueKey('item-add-wish')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('item-not-linked')), findsOneWidget);
    await shot(t, '1-not-linked');
    await tapKey(t, 'item-link-line');
    // A workshop part: which car first.
    await t.tap(find.text('997'));
    await t.pumpAndSettle();
    await shot(t, '2-pick-line');
    await t.enterText(find.byType(TextField).last, 'shaft');
    await t.pumpAndSettle();
    await t.tap(find.text('Driveshaft'));
    await t.pumpAndSettle();
    await t.runAsync(settleDown);
    await t.pumpAndSettle();
    final shaft = st.buildOf('p').singleWhere((b) => b.id == 'shaft');
    expect(shaft.items, ['fog1']);
    expect(st.item('fog1')!.state, 'In stock', reason: 'still a spare');
    expect(find.text('Part line: Driveshaft'), findsOneWidget);
    expect(find.byKey(const ValueKey('item-not-linked')), findsNothing);
    expect(free(st), isNot(contains('fog1')));
    await shot(t, '3-linked');

    // Unlink from the same page.
    await tapKey(t, 'item-unlink-shaft');
    await t.runAsync(settleDown);
    await t.pumpAndSettle();
    expect(st.buildOf('p').singleWhere((b) => b.id == 'shaft').items, isEmpty);
  });

  testWidgets('a line on the car: "the one fitted" fits it there', (t) async {
    final st = await setUp(t);
    await open(t, st, ItemPage(item: st.item('fog1')));
    await tapKey(t, 'item-link-line');
    await t.tap(find.text('997'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'Fog light left');
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(
        of: find.byType(ListTile),
        matching: find.text('Fog light left'),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Fog light left is on the car'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('line-fitted')));
    await t.pumpAndSettle();
    // When was it fitted? Take the first offer.
    await t.tap(find.byType(SimpleDialogOption).first);
    await t.pumpAndSettle();
    await t.runAsync(settleDown);
    await t.pumpAndSettle();
    final i = st.item('fog1')!;
    expect(i.state, 'Fitted');
    expect(i.slot, 'fogL');
  });

  testWidgets('add a spare to a new Work done from its page', (t) async {
    final st = await setUp(t);
    await open(t, st, ItemPage(item: st.item('fog2')));
    await tapKey(t, 'item-add-job');
    await t.tap(find.text('997'));
    await t.pumpAndSettle();
    expect(find.text('Water pump replaced'), findsOneWidget);
    await shot(t, '4-pick-work-done');
    await t.tap(find.byKey(const ValueKey('job-new')));
    await t.pumpAndSettle();
    expect(find.text('Fitted LED fog light'), findsOneWidget);
    expect(find.textContaining('LED fog light'), findsWidgets);
    await shot(t, '5-work-done-editor');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    await t.runAsync(settleDown);
    await t.pumpAndSettle();
    final j = st
        .jobsOf('p')
        .singleWhere((j) => j.title == 'Fitted LED fog light');
    expect(j.parts.single.item, 'fog2');
    expect(st.item('fog2')!.state, 'Fitted');
    expect(find.text('Work done: Fitted LED fog light'), findsOneWidget);
  });

  testWidgets('add a spare to a wishlist item from its page', (t) async {
    final st = await setUp(t);
    await open(t, st, ItemPage(item: st.item('fog1')));
    await tapKey(t, 'item-add-wish');
    await t.tap(find.text('997'));
    await t.pumpAndSettle();
    await t.tap(find.text('Fog lights'));
    await t.pumpAndSettle();
    await t.runAsync(settleDown);
    await t.pumpAndSettle();
    final w = st.wishOf('p').singleWhere((w) => w.id == 'lights');
    expect(w.needs.single.items, ['fog1']);
    expect(find.text('Wishlist: Fog lights'), findsOneWidget);
  });

  testWidgets('Spares tab: "Not linked anywhere" filter', (t) async {
    final st = await setUp(t);
    await t.runAsync(() async {
      await st.linkSpare(
        st.item('fog1')!,
        'p',
        st.buildOf('p').singleWhere((b) => b.id == 'shaft'),
      );
      await settleDown();
    });
    await open(t, st, Scaffold(body: CarPartsView(car: st.car('p')!)));
    await t.tap(find.textContaining('Spares ('));
    await t.pumpAndSettle();
    expect(find.text('LED fog light × 2'), findsOneWidget);
    await t.tap(find.textContaining('Not linked anywhere ('));
    await t.pumpAndSettle();
    await shot(t, '6-not-linked-filter');
    expect(find.text('LED fog light × 2'), findsNothing);
    expect(find.text('LED fog light'), findsOneWidget, reason: 'fog2 only');
    expect(find.text('Trim clip × 10'), findsOneWidget);
  });
}
