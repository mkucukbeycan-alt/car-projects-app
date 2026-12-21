// A part and its own purchase in one Work done count once (owner
// 2026-12-21: "How do we avoid double counts especially adding the same
// part's physical part and cost separately to a work done?"), and
// wishlist items carry the costs of their linked parts into Work done
// ("80% of costs still on wish list items… parts are there, only labor is
// waiting"). With SHOTS=1 it writes screenshots:
// SHOTS=1 flutter test --update-goldens test/counted_once_test.dart
import 'dart:io';

import 'package:carprojects/allocation.dart';
import 'package:carprojects/screens/inventory.dart' show ItemPage;
import 'package:carprojects/screens/jobs.dart' show JobEditor;
import 'package:carprojects/screens/notebook.dart' show WishEditor;
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'parts_first_test.dart' show loadFonts;
import 'stage3_test.dart' show carDoc, fit, garage, item, job, settleDown;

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
      const Offset(0, -500),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('Paid for in the cost line'), findsWidgets);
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
      });
      await open(
        t,
        st,
        WishEditor(car: st.car('p')!, item: st.wishOf('p').single),
      );
      await t.scrollUntilVisible(
        find.byKey(const ValueKey('wish-costs-parts')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      expect(find.textContaining('In its linked parts'), findsOneWidget);
      expect(find.textContaining('Paid so far'), findsOneWidget);
      await shot(t, '2-wish-parts-costs');
    });
  });
}
