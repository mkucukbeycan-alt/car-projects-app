// A part and its own purchase in one Work done count once (owner
// 2026-12-21: "How do we avoid double counts especially adding the same
// part's physical part and cost separately to a work done?"), and
// wishlist items carry the costs of their linked parts into Work done
// ("80% of costs still on wish list items… parts are there, only labor is
// waiting"). With SHOTS=1 it writes screenshots:
// SHOTS=1 flutter test --update-goldens test/counted_once_test.dart
import 'dart:io';

import 'package:carprojects/allocation.dart';
import 'package:carprojects/job_parts.dart' show partShareLines;
import 'package:carprojects/screens/inventory.dart' show ItemPage;
import 'package:carprojects/screens/jobs.dart' show JobEditor;
import 'package:carprojects/screens/notebook.dart' show WishEditor;
import 'package:carprojects/store.dart';
import 'package:garage_money/garage_money.dart' show Rate;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'parts_first_test.dart' show loadFonts;
import 'stage3_test.dart' show carDoc, col, fit, garage, item, job, settleDown;

final shots = Platform.environment['SHOTS'] == '1';

Future<void> shot(WidgetTester t, String name) async {
  if (!shots) return;
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('shots/counted_once/$name.png'),
  );
}

/// A hand line linking the whole fog light purchase (EUR 100.01).
Map<String, dynamic> fogLine() => {
  'item': 'LED fog lights pair',
  'pb': 'EUR',
  'costIds': ['fogs'],
};

double used(Store st, String job) => jobShare(
  st.jobsOf('p').singleWhere((j) => j.id == job).data,
  'fogs',
  100.01,
);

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

void main() {
  group('a part and its own purchase in one Work done', () {
    test('saved together: counted once, on the hand line', () async {
      final (db, st) = await garage();
      final r = await st.saveJobAllocated(
        'p',
        job(
          'Fog lights',
          '2026-05-10',
          [fit('p1', 'fog1', 'fogL')],
          lines: [fogLine()],
        ),
      );
      expect(r.ok, isTrue, reason: r.message);
      await settleDown();
      final j = st.jobsOf('p').single;
      expect(j.lines.length, 1, reason: 'no second line for the part');
      expect(used(st, j.id), closeTo(100.01, 0.001));
      expect((await item(db, 'fog1')).state, 'Fitted');
    });

    test('without the hand line the part carries its share', () async {
      final (_, st) = await garage();
      final r = await st.saveJobAllocated(
        'p',
        job('Fog light', '2026-05-10', [fit('p1', 'fog1', 'fogL')]),
      );
      expect(r.ok, isTrue, reason: r.message);
      await settleDown();
      final j = st.jobsOf('p').single;
      expect(j.lines.single.part, 'p1');
      expect(used(st, j.id), 50.0);
    });
  });

  testWidgets('part page: its purchase is in a Work done that does not list '
      'it; "Yes, fitted by it" records every piece there', (t) async {
    t.view.physicalSize = const Size(1236, 2700);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    if (shots) await t.runAsync(loadFonts);
    late Store st;
    late String id;
    await t.runAsync(() async {
      final (_, s) = await garage();
      st = s;
      final r = await st.saveJobAllocated(
        'p',
        job('Fog lights', '2026-05-10', const [], lines: [fogLine()]),
      );
      id = r.id;
      await settleDown();
    });
    await open(t, st, ItemPage(item: st.item('fog1')));
    final card = find.byKey(ValueKey('item-paid-by-$id'));
    await t.scrollUntilVisible(
      card,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    expect(
      find.textContaining('Its purchase is in the Work done “Fog lights”'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('item-not-linked')), findsNothing);
    expect(find.text('Yes, fitted by it (all 2 pieces)…'), findsOneWidget);
    await shot(t, '1-purchase-in-work-done');
    await t.tap(find.byKey(ValueKey('item-fitted-by-$id')));
    await t.pumpAndSettle();
    // No question: the cost line pays for the pieces, counted once.
    await t.drag(
      find
          .descendant(
            of: find.byType(JobEditor),
            matching: find.byType(Scrollable),
          )
          .first,
      const Offset(0, -700),
    );
    await t.pumpAndSettle();
    expect(find.text('LED fog light'), findsOneWidget, reason: 'one row');
    expect(find.text('Fitted · 2 pieces'), findsOneWidget);
    expect(find.text('LED fog lights pair'), findsNothing);
    expect(find.text('€100.01'), findsOneWidget, reason: 'its purchase');
    await shot(t, '2-work-done-with-pieces');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    await t.runAsync(settleDown);
    final after = st.jobsOf('p').singleWhere((x) => x.id == id);
    expect(after.parts.map((p) => p.item).toSet(), {'fog1', 'fog2'});
    expect(after.lines.single.part, isEmpty, reason: 'only the cost line');
    expect(used(st, id), closeTo(100.01, 0.001));
    expect(st.item('fog1')!.state, 'Fitted');
    expect(st.item('fog2')!.state, 'Fitted');
  });

  group('wishlist parts into Work done', () {
    Future<Store> withWish({bool line = false}) async {
      final (db, st) = await garage();
      await carDoc(db, 'p').collection('wish').doc('lights').set({
        'title': 'Fog lights',
        'need': 'must',
        'status': 'Open',
        'ord': 1,
        'needs': [
          {
            'k': 'n1',
            'name': 'LED fog light',
            'items': ['fog1', 'fog2'],
          },
        ],
        if (line) 'lines': [fogLine()],
      });
      await settleDown();
      return st;
    }

    test(
      'Done with parts fitted: they are fitted, with their shares',
      () async {
        final st = await withWish();
        final w = st.wishOf('p').single;
        await st.wishToWork('p', w, date: '2026-06-01', fitParts: true);
        await settleDown();
        final j = st.jobsOf('p').single;
        expect(j.parts.map((p) => p.item).toSet(), {'fog1', 'fog2'});
        expect(used(st, j.id), closeTo(100.01, 0.001));
        expect(st.item('fog1')!.state, 'Fitted');
        expect(st.wishOf('p').single.status, 'Done');
      },
    );

    test('Done when the wish also links the purchase: counted once', () async {
      final st = await withWish(line: true);
      final w = st.wishOf('p').single;
      await st.wishToWork('p', w, date: '2026-06-01', fitParts: true);
      await settleDown();
      final j = st.jobsOf('p').single;
      expect(j.parts.length, 2);
      expect(j.lines.length, 1);
      expect(used(st, j.id), closeTo(100.01, 0.001));
      expect(st.item('fog2')!.state, 'Fitted');
    });

    test('Done without fitting: parts stay spares', () async {
      final st = await withWish();
      await st.wishToWork('p', st.wishOf('p').single, date: '2026-06-01');
      await settleDown();
      expect(st.jobsOf('p').single.parts, isEmpty);
      expect(st.item('fog1')!.state, 'In stock');
    });

    testWidgets('wishlist item shows what its linked parts hold', (t) async {
      t.view.physicalSize = const Size(1236, 2700);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      if (shots) await t.runAsync(loadFonts);
      late Store st;
      await t.runAsync(() async {
        st = await withWish();
        await st.setShowAll(false);
        await settleDown();
        // Without any rate the total would say that it misses amounts.
        st.rates = const [Rate('2026-01-02', 40, 42)];
      });
      await open(
        t,
        st,
        WishEditor(car: st.car('p')!, item: st.wishOf('p').single),
      );
      await t.scrollUntilVisible(
        find.byKey(const ValueKey('uses-total')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      expect(find.text('In hand · 2 pieces'), findsOneWidget);
      expect(find.text('€100.01'), findsOneWidget);
      expect(find.text('Paid so far'), findsOneWidget);
      await shot(t, '2-wish-parts-costs');
    });
  });

  group('parts with no stored share (owner 2026-12-21: Mustang)', () {
    // Two purchases of the 997: knobs (30, one part) and handles (20, on
    // the Work done "Door panels" by hand). Parts made without a share.
    Future<Store> setUpNoShare() async {
      final (db, st) = await garage();
      final costs = carDoc(db, 'p').collection('costs');
      for (final (id, name, v) in [
        ('knob', 'Kapı kilidi düğmesi', 30.0),
        ('handle', 'İç kapı kolu (2 adet)', 20.0),
      ]) {
        await costs.doc(id).set({
          'item': name,
          'tutar': v,
          'pb': 'EUR',
          'tarih': '2025-04-22',
          'inv': 'parts',
        });
      }
      for (final (id, name, cost) in [
        ('k1', 'Door lock knobs', 'knob'),
        ('h1', 'Interior door handle', 'handle'),
      ]) {
        await col(db, 'inventory').doc(id).set({
          'name': name,
          'state': 'In stock',
          'carId': 'p',
          'costCar': 'p',
          'cost': cost,
          'src': 'purchase',
          'createdAt': '2026-12-14',
        });
      }
      await st.saveJobAllocated(
        'p',
        job(
          'Door panels',
          '2026-10-01',
          const [],
          lines: [
            {
              'item': 'İç kapı kolu (2 adet)',
              'pb': 'EUR',
              'costIds': ['handle'],
            },
          ],
        ),
      );
      await carDoc(db, 'p').collection('wish').doc('trim').set({
        'title': 'Interior trim',
        'need': 'must',
        'status': 'Open',
        'ord': 1,
        'needs': [
          {
            'k': 'n1',
            'name': 'Door lock knobs',
            'items': ['k1'],
          },
          {
            'k': 'n2',
            'name': 'Interior door handle',
            'items': ['h1'],
          },
        ],
      });
      await settleDown();
      return st;
    }

    test('wish money: the knob counts, the handle is paid elsewhere', () async {
      final st = await setUpNoShare();
      final items = {for (final i in st.items) i.id: i};
      final whole = {'knob': 30.0, 'handle': 20.0};
      final m = partShareLines(
        [items['k1']!, items['h1']!],
        items,
        'p',
        (c) => whole[c] ?? 0,
        taken: (c) => usesOf(
          c,
          whole[c] ?? 0,
          st.jobsOf('p'),
        ).fold(0.0, (a, u) => a + u.$2),
      );
      expect(m.lines.single['shares'], {'knob': 30.0});
      expect(m.paidElsewhere.single.id, 'h1');
    });

    test('Done: the knob is fitted with its whole purchase', () async {
      final st = await setUpNoShare();
      final w = st.wishOf('p').singleWhere((w) => w.id == 'trim');
      await st.wishToWork('p', w, date: '2026-12-21', fitParts: true);
      await settleDown();
      final j = st.jobsOf('p').singleWhere((j) => j.title == 'Interior trim');
      expect(jobShare(j.data, 'knob', 30), 30.0);
      expect(jobShare(j.data, 'handle', 20), 0, reason: 'paid in Door panels');
      expect(st.item('k1')!.state, 'Fitted');
    });

    testWidgets('wishlist item shows both', (t) async {
      t.view.physicalSize = const Size(1236, 2700);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      if (shots) await t.runAsync(loadFonts);
      late Store st;
      await t.runAsync(() async {
        st = await setUpNoShare();
        await st.setShowAll(false);
        await settleDown();
      });
      await open(
        t,
        st,
        WishEditor(
          car: st.car('p')!,
          item: st.wishOf('p').singleWhere((w) => w.id == 'trim'),
        ),
      );
      await t.scrollUntilVisible(
        find.byKey(const ValueKey('uses-total')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      expect(find.textContaining('paid in “Door panels”'), findsOneWidget);
      await shot(t, '3-wish-no-share-parts');
    });
  });

  test('a Work done put under a wishlist job is a done step of it', () async {
    final (db, st) = await garage();
    await carDoc(db, 'p').collection('wish').doc('trim').set({
      'title': 'Interior panels and trim',
      'need': 'must',
      'status': 'In progress',
      'ord': 1,
    });
    final r = await st.saveJobAllocated(
      'p',
      job('Door panel refurbishment', '2026-10-01', const []),
    );
    await settleDown();
    final j = st.jobsOf('p').singleWhere((x) => x.id == r.id);
    final parent = st.wishOf('p').single;
    await st.putJobUnderWish('p', j, parent);
    await settleDown();
    final step = st.wishOf('p').singleWhere((w) => w.job == j.id);
    expect(step.parent, 'trim');
    expect(step.status, 'Done');
    expect(step.title, 'Door panel refurbishment');
    expect(st.jobsOf('p').single.data['wish'], step.id);
    // Moving it again moves the same step, no second one.
    await carDoc(db, 'p').collection('wish').doc('other').set({
      'title': 'Interior',
      'status': 'Open',
      'ord': 2,
    });
    await settleDown();
    await st.putJobUnderWish(
      'p',
      j,
      st.wishOf('p').singleWhere((w) => w.id == 'other'),
      mine: step,
    );
    await settleDown();
    expect(st.wishOf('p').where((w) => w.job == j.id).single.parent, 'other');
  });
}
