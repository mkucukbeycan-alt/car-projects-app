// A part already fitted can be recorded in a Work done (owner 2026-12-24:
// "I cannot select parts but only costs for a work done!!" about the
// Mustang's fitted 2" drop spindles). The Work done records that it
// fitted the part; the part stays where it is, whatever the dates.
import 'package:carprojects/screens/inventory.dart' show ItemPage;
import 'package:carprojects/screens/jobs.dart' show JobEditor;
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'stage3_test.dart' show carDoc, col, garage, item, job, settleDown;

/// Spindles fitted on the 997's door trim line by "Fit a part I have…":
/// stored Fitted, while the history (made on import) says In stock.
Future<void> spindles(dynamic db) async {
  await col(db, 'inventory').doc('sp').set({
    'name': '2" drop spindles',
    'state': 'Fitted',
    'carId': 'p',
    'slot': 'trim',
    'createdAt': '2026-12-14',
    'history': [
      {
        'id': 'base',
        'act': 'baseline',
        'state': 'In stock',
        'car': 'p',
        'date': '2026-12-14',
      },
    ],
  });
  await carDoc(db, 'p').collection('build').doc('trim').update({
    'items': ['sp'],
  });
}

Map<String, dynamic> fitNoSlot(String e, String item) => {
  'e': e,
  'act': 'fitted',
  'item': item,
};

void main() {
  for (final date in ['2025-02', '2027-01-05', '']) {
    test(
      'a fitted part in a Work done dated "$date" stays on its line',
      () async {
        final (db, st) = await garage();
        await spindles(db);
        await settleDown();
        final r = await st.saveJobAllocated(
          'p',
          job('Front suspension', date, [fitNoSlot('p1', 'sp')]),
        );
        expect(r.ok, isTrue, reason: r.message);
        await settleDown();
        final i = await item(db, 'sp');
        expect(i.state, 'Fitted');
        expect(i.carId, 'p');
        expect(i.slot, 'trim');
        expect(i.history.where((h) => h['act'] == 'fitted').length, 1);
        final j = st.jobsOf('p').single;
        expect(j.parts.single.item, 'sp');
        expect(j.parts.single.slot, 'trim', reason: 'the line it is on');
        // Taking it out of the Work done again leaves it fitted too.
        final r2 = await st.saveJobAllocated(
          'p',
          job('Front suspension', date, const []),
          id: j.id,
        );
        expect(r2.ok, isTrue, reason: r2.message);
        await settleDown();
        final k = await item(db, 'sp');
        expect(k.state, 'Fitted');
        expect(k.slot, 'trim');
      },
    );
  }

  Future<Store> openPage(WidgetTester t, Widget Function(Store) page) async {
    t.view.physicalSize = const Size(1236, 2700);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    late Store st;
    await t.runAsync(() async {
      final (db, s) = await garage();
      st = s;
      await spindles(db);
      await settleDown();
    });
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(
      StoreScope(
        store: st,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          navigatorKey: nav,
          builder: (c, child) => StoreScope(store: st, child: child!),
          home: const Scaffold(body: SizedBox()),
        ),
      ),
    );
    nav.currentState!.push(MaterialPageRoute(builder: (_) => page(st)));
    await t.pumpAndSettle();
    return st;
  }

  testWidgets('part page of a fitted part offers "Add to a Work done…"', (
    t,
  ) async {
    await openPage(t, (st) => ItemPage(item: st.item('sp')!));
    await t.scrollUntilVisible(
      find.byKey(const ValueKey('item-add-job')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('item-add-job')), findsOneWidget);
  });

  testWidgets('Work done > Fitted lists parts already on the car', (t) async {
    await openPage(t, (st) => JobEditor(car: st.car('p')!));
    final btn = find.ancestor(
      of: find.text('Fitted'),
      matching: find.bySubtype<ButtonStyleButton>(),
    );
    await t.scrollUntilVisible(
      btn,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    t.widget<ButtonStyleButton>(btn.first).onPressed!();
    await t.pumpAndSettle();
    expect(find.textContaining('2" drop spindles'), findsOneWidget);
    expect(find.textContaining('already fitted'), findsOneWidget);
  });
}
