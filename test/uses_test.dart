// One list and one Add for parts and costs (owner 2026-12-24: "still
// confusing is that cost & parts/spares vs link to work done / wish
// list"). With SHOTS=1 it writes screenshots:
// SHOTS=1 flutter test --update-goldens test/uses_test.dart
import 'dart:io';

import 'package:carprojects/allocation.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/screens/jobs.dart' show JobEditor;
import 'package:carprojects/screens/notebook.dart' show WishEditor;
import 'package:carprojects/store.dart';
import 'package:carprojects/theme.dart';
import 'package:carprojects/uses.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'parts_first_test.dart' show loadFonts;
import 'stage3_test.dart' show carDoc, col, garage, settleDown;

final shots = Platform.environment['SHOTS'] == '1';

Future<void> shot(WidgetTester t, String name) async {
  if (!shots) return;
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('shots/uses/$name.png'),
  );
}

/// The Mustang with the example of the mock-up, in the everyday view.
Future<Store> mustang(WidgetTester t, {bool wish = false}) async {
  t.view.physicalSize = const Size(1236, 2700);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  if (shots) await t.runAsync(loadFonts);
  late Store st;
  await t.runAsync(() async {
    final (db, s) = await garage();
    st = s;
    final costs = carDoc(db, 'm').collection('costs');
    for (final (id, name, v, d, inv) in [
      ('bush', 'Prothane viraj burcu', 1850, '2026-03-14', 'parts'),
      ('links', 'Rear sway bar end links x4', 2400, '2026-05-02', 'parts'),
      ('labour', 'Axle workshop, labour', 3000, '2026-12-12', 'none'),
    ]) {
      await costs.doc(id).set({
        'item': name,
        'tutar': v,
        'pb': 'TL',
        'tarih': d,
        'type': 'maintenance',
        'inv': inv,
      });
    }
    for (final (id, name, cost, u) in [
      ('b1', 'Rear sway bar bushings', 'bush', null),
      for (var k = 1; k <= 4; k++)
        ('l$k', 'Rear sway bar end link #$k', 'links', 600.0),
      ('grease', 'Bushing grease', '', null),
    ]) {
      await col(db, 'inventory').doc(id).set({
        'name': name,
        'carId': 'm',
        'state': 'In stock',
        if (cost.isNotEmpty) 'costCar': 'm',
        if (cost.isNotEmpty) 'cost': cost,
        'unitCost': ?u,
        'pb': 'TL',
        'createdAt': '2026-05-02',
      });
    }
    await col(db, 'meta').doc('kur').set({
      'rows': [
        {'d': '2024-01-01', 'u': 40.0, 'e': 45.0},
      ],
    });
    if (wish) {
      await carDoc(db, 'm').collection('wish').doc('w').set({
        'title': 'Rear sway bar bushings replacement',
        'need': 'must',
        'status': 'Open',
        'ord': 1,
      });
    } else {
      await carDoc(db, 'm').collection('jobs').doc('j').set({
        'tarih': '2026-12-20',
        'title': 'Rear sway bar bushings replacement',
        'type': 'maintenance',
        'lines': <Map<String, dynamic>>[],
      });
    }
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
        theme: ThemeData(
          fontFamily: 'Roboto',
          scaffoldBackgroundColor: PL.bg,
          colorScheme: const ColorScheme.dark(
            primary: PL.red,
            onPrimary: Colors.white,
            secondary: PL.yellow,
            onSecondary: PL.bg,
            surface: PL.bg,
            outline: PL.muted,
            outlineVariant: PL.border,
          ),
        ),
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
  final f = find.byKey(ValueKey(key));
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> save(WidgetTester t, bool Function() ready) async {
  await t.tap(find.text('Save'));
  await t.runAsync(() async {
    for (var k = 0; k < 30 && !ready(); k++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    await settleDown();
  });
  await t.pumpAndSettle();
}

void main() {
  group('money of pieces', () {
    final all = [
      for (var k = 1; k <= 4; k++)
        Item('l$k', {
          'name': 'Link #$k',
          'state': 'In stock',
          'costCar': 'm',
          'cost': 'links',
          'unitCost': 600,
          'pb': 'TL',
        }),
    ];
    Job other(double share) => Job('o', {
      'title': 'Front links',
      'lines': [
        {
          'item': 'x',
          'costIds': ['links'],
          'shares': {'links': share},
        },
      ],
    });
    PiecesMoney money(Iterable<Item> g, [List<Job> jobs = const []]) =>
        moneyOf(g, all: all, car: 'm', whole: (_) => 2400, jobs: jobs);

    test('each piece brings its share', () {
      expect(money(all.take(2)).sum, 1200);
      expect(money(all).sum, 2400);
    });

    test('never more than another Work done leaves', () {
      final m = money(all, [other(1200)]);
      expect(m.sum, 1200, reason: 'two of the four no longer fit');
      expect(m.why, NoMoney.elsewhere);
      expect(m.paidIn, ['Front links']);
      expect(money(all, [other(2400)]).lines, isEmpty);
    });

    test('a purchase needs its own row only when parts do not add up', () {
      expect(toldByParts('links', 'm', 2400, all), isTrue);
      expect(toldByParts('links', 'm', 2700, all), isFalse);
      expect(toldByParts('labour', 'm', 3000, all), isFalse);
    });
  });

  testWidgets('Work done: one search, a part and its purchase are one row, '
      'counted once', (t) async {
    final st = await mustang(t);
    await open(t, st, JobEditor(car: st.car('m')!, job: st.jobsOf('m').single));
    await shot(t, '1-empty');
    await tapKey(t, 'uses-add');
    expect(find.text('Rear sway bar bushings'), findsOneWidget);
    expect(
      find.text('Prothane viraj burcu'),
      findsNothing,
      reason: 'its purchase is the same row',
    );
    // Found by the words of the purchase too.
    await t.enterText(find.byKey(const ValueKey('uses-search')), 'viraj');
    await t.pumpAndSettle();
    expect(find.text('Rear sway bar bushings'), findsOneWidget);
    expect(find.text('Axle workshop, labour'), findsNothing);
    await t.enterText(find.byKey(const ValueKey('uses-search')), '');
    await t.pumpAndSettle();
    await tapKey(t, 'uses-part-b1');
    await tapKey(t, 'uses-part-l1');
    await tapKey(t, 'uses-cost-labour');
    expect(find.text('Add 3 · 7,250 ₺'), findsOneWidget);
    await shot(t, '2-search');
    await tapKey(t, 'uses-done');
    expect(find.text('Fitted · 4 pieces'), findsOneWidget);
    // Only two of the links were used.
    await t.tap(find.text('Rear sway bar end link'));
    await t.pumpAndSettle();
    await tapKey(t, 'use-less');
    await tapKey(t, 'use-less');
    expect(find.text('2 of 4'), findsOneWidget);
    expect(find.text('Left for other jobs'), findsOneWidget);
    expect(find.text('1,200 ₺'), findsNWidgets(3), reason: 'row, here, left');
    await shot(t, '4-pieces');
    await tapKey(t, 'use-ok');
    expect(find.text('Fitted · 2 pieces'), findsOneWidget);
    await shot(t, '3-list');
    await save(t, () => st.jobsOf('m').single.parts.isNotEmpty);
    final j = st.jobsOf('m').single;
    double used(String c, double whole) => jobShare(j.data, c, whole);
    expect(used('bush', 1850), 1850);
    expect(used('links', 2400), 1200);
    expect(used('labour', 3000), 3000);
    expect(st.item('b1')!.state, 'Fitted');
    expect(
      [for (var k = 1; k <= 4; k++) st.item('l$k')!.state],
      ['Fitted', 'Fitted', 'In stock', 'In stock'],
    );
  });

  testWidgets('Work done: a new part with a price is saved in Costs and '
      'Parts, and counted once', (t) async {
    final st = await mustang(t);
    await open(t, st, JobEditor(car: st.car('m')!, job: st.jobsOf('m').single));
    await tapKey(t, 'uses-add');
    await t.enterText(find.byKey(const ValueKey('uses-search')), 'Bracket');
    await t.pumpAndSettle();
    await tapKey(t, 'uses-new');
    await t.enterText(find.byKey(const ValueKey('new-use-amount')), '450');
    await t.pumpAndSettle();
    expect(find.textContaining('Paid on'), findsOneWidget);
    await shot(t, '7-new');
    await t.tap(find.byKey(const ValueKey('new-use-add')));
    await t.runAsync(() async {
      for (var k = 0; k < 20; k++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      await settleDown();
    });
    await t.pumpAndSettle();
    expect(find.text('Bracket'), findsOneWidget);
    await save(t, () => st.jobsOf('m').single.parts.isNotEmpty);
    final c = st.costsOf('m').singleWhere((c) => c.item == 'Bracket');
    final i = st.items.singleWhere((i) => i.name == 'Bracket');
    expect((c.tutar, c.pb, c.tarih), (450, 'TL', '2026-12-20'));
    expect((i.cost, i.state), (c.id, 'Fitted'));
    expect(jobShare(st.jobsOf('m').single.data, c.id, 450), 450);
  });

  testWidgets('Work done: labour typed with an amount is one typed row', (
    t,
  ) async {
    final st = await mustang(t);
    await open(t, st, JobEditor(car: st.car('m')!, job: st.jobsOf('m').single));
    await tapKey(t, 'uses-add');
    await tapKey(t, 'uses-new');
    await t.enterText(find.byKey(const ValueKey('new-use-name')), 'Welding');
    await t.enterText(find.byKey(const ValueKey('new-use-amount')), '900');
    await t.tap(find.text('Labour or service'));
    await t.pumpAndSettle();
    await tapKey(t, 'new-use-add');
    expect(find.text('Paid, typed here'), findsOneWidget);
    await save(t, () => st.jobsOf('m').single.lines.isNotEmpty);
    final l = st.jobsOf('m').single.lines.single;
    expect((l.item, l.tutar, l.pb), ('Welding', 900, 'TL'));
  });

  testWidgets('Wishlist: the same list; Mark as done moves it all and leaves '
      'out what is not bought', (t) async {
    final st = await mustang(t, wish: true);
    await open(
      t,
      st,
      WishEditor(car: st.car('m')!, item: st.wishOf('m').single),
    );
    await tapKey(t, 'uses-add');
    await tapKey(t, 'uses-part-b1');
    await tapKey(t, 'uses-part-l1');
    await tapKey(t, 'uses-cost-labour');
    await tapKey(t, 'uses-done');
    await tapKey(t, 'uses-add');
    await t.enterText(
      find.byKey(const ValueKey('uses-search')),
      'New bracket bolts',
    );
    await t.pumpAndSettle();
    await tapKey(t, 'uses-new');
    await tapKey(t, 'new-use-add');
    await t.ensureVisible(find.text('Rear sway bar end link'));
    await t.tap(find.text('Rear sway bar end link'));
    await t.pumpAndSettle();
    await tapKey(t, 'use-less');
    await tapKey(t, 'use-less');
    expect(find.text('2 of 4'), findsOneWidget);
    await tapKey(t, 'use-ok');
    expect(find.text('In hand · 2 pieces'), findsOneWidget);
    expect(find.text('Still to buy'), findsOneWidget);
    expect(find.text('\$151'), findsOneWidget, reason: '6,050 TL at 40');
    await shot(t, '5-wishlist');
    await tapKey(t, 'wish-mark-done');
    expect(find.text('Not bought, so it is left out'), findsOneWidget);
    expect(find.textContaining('Becomes fitted on'), findsNWidgets(2));
    await tapKey(t, 'wish-done-date');
    await t.tap(find.textContaining('Today ('));
    await t.pumpAndSettle();
    await shot(t, '6-done');
    await t.tap(find.byKey(const ValueKey('wish-done-record')));
    await t.runAsync(() async {
      for (var k = 0; k < 40 && st.wishOf('m').single.job.isEmpty; k++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await settleDown();
    });
    await t.pumpAndSettle();
    final j = st.jobsOf('m').single;
    expect(j.parts.map((p) => p.item), ['b1', 'l1', 'l2']);
    expect(jobShare(j.data, 'bush', 1850), 1850);
    expect(jobShare(j.data, 'links', 2400), 1200);
    expect(jobShare(j.data, 'labour', 3000), 3000);
    expect(st.wishOf('m').single.status, 'Done');
    expect(st.item('l3')!.state, 'In stock');
  });
}
