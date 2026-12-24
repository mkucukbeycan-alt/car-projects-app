// The agreed skeleton (owner 2026-12-08, evening): with Settings > Show
// everything off (the default), the everyday screens show and ask only
// what the paper skeleton lists. Nothing is deleted: switching it on
// brings every tool back. With SHOTS=1 this also writes screenshots
// (flutter test --update-goldens test/skeleton_test.dart).
import 'package:carprojects/screens/cost_editor.dart' show CostEditor;
import 'package:carprojects/screens/inventory.dart' show ItemPage;
import 'package:carprojects/screens/jobs.dart' show JobEditor;
import 'package:carprojects/screens/notebook.dart' show WishEditor;
import 'package:carprojects/screens/vehicle.dart';
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'parts_first_test.dart' show shots, tapIn;
import 'parts_first_test.dart' as pf;
import 'stage3_test.dart' show col, garage, settleDown;

Future<Store> _simple(WidgetTester t) async {
  if (shots) await t.runAsync(pf.loadFonts);
  t.view.physicalSize = Size(1236, shots ? 2700 : 3600);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  late Store st;
  await t.runAsync(() async {
    final (db, s) = await garage();
    st = s;
    // garage() switches Show everything on for the older tests.
    await col(db, 'garageSettings').doc('main').set({'showAll': false});
    await settleDown();
  });
  expect(st.showAll, isFalse);
  return st;
}

final _nav = GlobalKey<NavigatorState>();

Future<void> _open(WidgetTester t, Store st, Widget page) async {
  await t.pumpWidget(
    StoreScope(
      store: st,
      child: MaterialApp(
        navigatorKey: _nav,
        theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
        home: page,
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> _shot(WidgetTester t, String name) async {
  if (!shots) return;
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('shots/skeleton/$name.png'),
  );
}

void main() {
  testWidgets('Add menu: the agreed lines only', (t) async {
    final st = await _simple(t);
    await _open(t, st, const VehiclePage(carId: 'p'));
    await t.tap(find.text('Add'));
    await t.pumpAndSettle();
    for (final l in [
      'Cost or purchase',
      'Photos',
      'Part or spare',
      'Shelf item (wax, paint, fluid, tool…)',
      'Work done',
      'Wishlist item',
      'Budget line',
      'Note or conclusion',
    ]) {
      expect(
        find.descendant(of: find.byType(BottomSheet), matching: find.text(l)),
        findsOneWidget,
        reason: l,
      );
    }
    for (final l in ['Part on a car', 'Maintenance done', 'Job done']) {
      expect(find.text(l), findsNothing, reason: l);
    }
    await _shot(t, '1-add-menu');
  });

  testWidgets('car sections: the skeleton; Show everything brings all back', (
    t,
  ) async {
    final st = await _simple(t);
    await _open(t, st, const VehiclePage(carId: 'p'));
    await t.tap(find.text('Sections'));
    await t.pumpAndSettle();
    for (final s in sectionsFor(false)) {
      expect(find.byKey(ValueKey('section-${s.name}')), findsOneWidget);
    }
    for (final s in [VSection.work, VSection.investigations]) {
      expect(find.byKey(ValueKey('section-${s.name}')), findsNothing);
    }
    expect(find.text('Costs & budget'), findsOneWidget);
    await _shot(t, '2-sections');
    await t.tap(find.byKey(const ValueKey('section-parts')));
    await t.pumpAndSettle();
    expect(find.textContaining('On the car ('), findsOneWidget);
    expect(find.textContaining('Spares ('), findsOneWidget);
    expect(find.textContaining('Shelf ('), findsOneWidget);
    expect(find.text('Build sheet'), findsNothing);
    await _shot(t, '3-parts');
    await t.tap(find.textContaining('Spares ('));
    await t.pumpAndSettle();
    await _shot(t, '4-spares');

    // The switch: every tool comes back, nothing was lost.
    await t.runAsync(() async {
      await st.setShowAll(true);
      await settleDown();
    });
    await t.pumpAndSettle();
    await t.tap(find.text('Sections'));
    await t.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('section-investigations')),
      findsOneWidget,
    );
  });

  testWidgets('a cost asks only what, amount, currency, date', (t) async {
    final st = await _simple(t);
    await _open(t, st, CostEditor(car: st.car('p')!));
    expect(find.text('What was it'), findsOneWidget);
    expect(find.text('Project tag (optional)'), findsNothing);
    expect(find.text('Counts against budget line'), findsNothing);
    expect(find.text('More (optional, for later)'), findsOneWidget);
    await _shot(t, '5-cost');
  });

  testWidgets('Work done has one Add for parts and costs', (t) async {
    final st = await _simple(t);
    await _open(t, st, JobEditor(car: st.car('p')!));
    expect(find.text('Parts fitted and taken off'), findsNothing);
    expect(find.byKey(const ValueKey('uses-add')), findsOneWidget);
    expect(find.text('Add line'), findsNothing);
    await _shot(t, '6-work-done');
  });

  testWidgets('a wish: what, how needed, why, note, status', (t) async {
    final st = await _simple(t);
    await _open(t, st, WishEditor(car: st.car('p')!));
    expect(find.text('Waits for…'), findsNothing);
    expect(find.text('Restoration project'), findsNothing);
    expect(find.text('Budget line (optional)'), findsNothing);
    expect(find.text('Why'), findsOneWidget);
    await _shot(t, '7-wish');
  });

  testWidgets('a spare can be marked "not sure, check"', (t) async {
    final st = await _simple(t);
    await _open(t, st, const ItemPage(carId: 'p'));
    await t.enterText(find.byType(TextField).first, 'Old side markers');
    await tapIn(t, find.text('In stock'));
    await tapIn(t, find.byKey(const ValueKey('item-unsure')));
    await t.pumpAndSettle();
    await _shot(t, '8-spare-not-sure');
    await tapIn(t, find.text('Save'));
    await t.runAsync(settleDown);
    await t.pumpAndSettle();
    final i = st.items.where((x) => x.name == 'Old side markers').single;
    expect(i.unsure, isTrue);
    expect(i.state, 'In stock');
    expect(i.carId, 'p');
    expect(i.toMap()['unsure'], isTrue);
  });
}
