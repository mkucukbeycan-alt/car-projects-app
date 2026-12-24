// Costs on wishlist items (owner 2026-12-19): expenses paid ahead are
// linked to the planned work, whole or a share, and move to the Work done
// record when it is recorded as done. With SHOTS=1 it writes screenshots:
// SHOTS=1 flutter test --update-goldens test/wish_costs_test.dart
import 'dart:io';

import 'package:carprojects/allocation.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/screens/notebook.dart' show WishEditor, WishTab;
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
    matchesGoldenFile('shots/wish_costs/$name.png'),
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
    await carDoc(db, 'm').collection('costs').doc('kit').set({
      'item': 'Amortisör takımı',
      'tutar': 4000,
      'pb': 'TL',
      'tarih': '2024-07-10',
    });
    final wish = carDoc(db, 'm').collection('wish');
    await wish.doc('front').set({
      'title': 'Front shock absorbers',
      'need': 'must',
      'status': 'Open',
      'ord': 1,
    });
    await wish.doc('rear').set({
      'title': 'Rear shock absorbers',
      'need': 'must',
      'status': 'Open',
      'ord': 2,
    });
    // Lira to dollar for the total, and the everyday (basic) view.
    await col(db, 'meta').doc('kur').set({
      'rows': [
        {'d': '2024-01-01', 'u': 32.0, 'e': 35.0},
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
  nav.currentState!.push(
    MaterialPageRoute(builder: (_) => Scaffold(body: page)),
  );
  await t.pumpAndSettle();
}

WishItem wish(Store st, String id) =>
    st.wishOf('m').singleWhere((w) => w.id == id);

Future<void> toCosts(WidgetTester t) async {
  await t.scrollUntilVisible(
    find.byKey(const ValueKey('uses-add')),
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await t.pumpAndSettle();
}

void main() {
  test('a wishlist item holds its share of a cost', () {
    final w = WishItem('front', {
      'title': 'Front shocks',
      'lines': [
        {
          'item': 'Kit',
          'costIds': ['kit'],
          'shares': {'kit': 2000},
        },
      ],
    });
    expect(w.lines.single.shares['kit'], 2000);
    expect(wishUsesOf('kit', 4000, [w]).single.$2, 2000);
    expect(wishUsesOf('kit', 4000, [w], exceptWish: 'front'), isEmpty);
  });

  testWidgets('link half a kit to the front shocks, the rest stays free', (
    t,
  ) async {
    final st = await setUp(t);
    await open(t, st, WishEditor(car: st.car('m')!, item: wish(st, 'front')));
    await toCosts(t);
    expect(find.textContaining('Nothing here yet'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('uses-add')));
    await t.pumpAndSettle();
    await t.tap(find.text('Amortisör takımı'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('uses-done')));
    await t.pumpAndSettle();
    // Half of it: the kit has front and rear shocks.
    await t.tap(find.text('Amortisör takımı'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('use-share-kit')));
    await t.pumpAndSettle();
    await shot(t, '2-share');
    await t.enterText(find.byKey(const ValueKey('wish-share-amount')), '2000');
    await t.tap(find.byKey(const ValueKey('wish-share-ok')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('use-ok')));
    await t.pumpAndSettle();
    expect(find.text('2,000 ₺'), findsOneWidget);
    expect(find.textContaining('part of 4,000 ₺'), findsOneWidget);
    await shot(t, '1-wish-costs');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    await t.runAsync(settleDown);
    final l = wish(st, 'front').lines.single;
    expect(l.costIds, ['kit']);
    expect(l.shares['kit'], 2000);
    expect(st.jobsOf('m'), isEmpty, reason: 'no Work done yet');

    // The rear item sees only what is left.
    await open(t, st, WishEditor(car: st.car('m')!, item: wish(st, 'rear')));
    await toCosts(t);
    await t.tap(find.byKey(const ValueKey('uses-add')));
    await t.pumpAndSettle();
    expect(
      find.textContaining(
        'still free of 4,000 ₺ (rest used by “wishlist: Front shock',
      ),
      findsOneWidget,
    );
    await shot(t, '3-picker-rest');
    await t.tap(find.text('Amortisör takımı'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('uses-done')));
    await t.pumpAndSettle();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    await t.runAsync(settleDown);
    expect(wish(st, 'rear').lines.single.shares['kit'], 2000);
  });

  testWidgets('recorded as Work done: its costs move there, linked once', (
    t,
  ) async {
    final st = await setUp(t);
    await t.runAsync(() async {
      await st.wishRef('m').doc('front').update({
        'lines': [
          {
            'item': 'Amortisör takımı',
            'pb': 'TL',
            'costIds': ['kit'],
            'shares': {'kit': 2000},
          },
        ],
      });
      await settleDown();
    });
    await open(t, st, WishTab(car: st.car('m')!));
    final row = find.ancestor(
      of: find.text('Front shock absorbers'),
      matching: find.byType(ListTile),
    );
    await t.tap(find.descendant(of: row, matching: find.byType(Checkbox)));
    await t.pumpAndSettle();
    expect(find.textContaining('with its cost'), findsOneWidget);
    expect(find.textContaining('The cost moves there'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('wish-done-date')));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Today ('));
    await t.pumpAndSettle();
    await shot(t, '4-done-dialog');
    await t.tap(find.byKey(const ValueKey('wish-done-record')));
    await t.pumpAndSettle();
    await t.runAsync(() async {
      for (var k = 0; k < 30 && wish(st, 'front').job.isEmpty; k++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await settleDown();
    });
    await t.pumpAndSettle();
    final w = wish(st, 'front');
    final j = st.jobsOf('m').single;
    expect(w.status, 'Done');
    expect(w.job, j.id);
    expect(w.lines, isEmpty, reason: 'moved, not copied');
    expect(j.title, 'Front shock absorbers');
    expect(j.lines.single.costIds, ['kit']);
    expect(j.lines.single.shares['kit'], 2000);
    // The rest of the kit is still free for the rear shocks.
    expect(usesOf('kit', 4000, st.jobsOf('m')).single.$2, 2000);
  });
}
