// Photos on wishlist items, and ticking Done offers to record it as Work
// done (owner 2026-12-15). With SHOTS=1 it writes screenshots.
import 'dart:io';

import 'package:carprojects/models.dart';
import 'package:carprojects/net_photo.dart';
import 'package:carprojects/screens/notebook.dart' show WishEditor, WishTab;
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'parts_first_test.dart' show loadFonts;
import 'stage3_test.dart' show carDoc, garage, settleDown;

final shots = Platform.environment['SHOTS'] == '1';

Future<void> shot(WidgetTester t, String name) async {
  if (!shots) return;
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('shots/wish_photos/$name.png'),
  );
}

Future<Store> setUp(WidgetTester t) async {
  t.view.physicalSize = const Size(1236, 3000);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  NetPhoto.debugBuilder = (url, fit) =>
      const ColoredBox(color: Color(0xFF6B6B6B), child: SizedBox.expand());
  addTearDown(() => NetPhoto.debugBuilder = null);
  if (shots) await t.runAsync(loadFonts);
  late Store st;
  await t.runAsync(() async {
    final (db, s) = await garage();
    st = s;
    final ph = carDoc(db, 'm').collection('photos');
    for (final (id, taken) in [
      ('ph1', '2026-11-02'),
      ('ph2', '2026-12-01'),
      ('ph3', '2026-12-10'),
    ]) {
      await ph.doc(id).set({
        'url': 'https://x/$id.jpg',
        'role': 'During',
        'tarih': '2026-12-12',
        'taken': taken,
      });
    }
    await carDoc(db, 'm').collection('wish').doc('paint').set({
      'title': 'Engine bay paint',
      'need': 'better',
      'status': 'In progress',
      'note': 'SEM satin black',
      'photos': ['ph1', 'ph2'],
      'ord': 1,
    });
    await carDoc(db, 'm').collection('jobs').doc('old').set({
      'tarih': '2026-10-01',
      'title': 'Seats recovered',
      'type': 'restoration',
    });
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

void main() {
  testWidgets('a wishlist item holds photos; adding one keeps it', (t) async {
    final st = await setUp(t);
    final w = st.wishOf('m').single;
    expect(w.photos, ['ph1', 'ph2']);
    await open(t, st, WishEditor(car: st.car('m')!, item: w));
    await t.scrollUntilVisible(
      find.byKey(const ValueKey('job-photos-add')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('job-photo-ph1')), findsOneWidget);
    expect(find.byKey(const ValueKey('job-photo-ph2')), findsOneWidget);
    await shot(t, '1-wish-photos');
    await t.tap(find.byKey(const ValueKey('job-photos-add')));
    await t.pumpAndSettle();
    await t.tap(find.text('Choose from car photos'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('pick-ph3')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('pick-photos-done')));
    await t.pumpAndSettle();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    await t.runAsync(settleDown);
    expect(st.wishOf('m').single.photos, ['ph1', 'ph2', 'ph3']);
    expect(st.jobsOf('m').length, 1, reason: 'no Work done made');
  });

  testWidgets('ticking Done records Work done with the photos', (t) async {
    final st = await setUp(t);
    await open(t, st, WishTab(car: st.car('m')!));
    final row = find.ancestor(
      of: find.text('Engine bay paint'),
      matching: find.byType(ListTile),
    );
    await t.tap(find.descendant(of: row, matching: find.byType(Checkbox)));
    await t.pumpAndSettle();
    expect(find.text('Record it as Work done too?'), findsOneWidget);
    expect(find.textContaining('with its 2 photos'), findsOneWidget);
    // No date yet: Record is off until a date is chosen (never today).
    final rec = find.byKey(const ValueKey('wish-done-record'));
    expect(t.widget<FilledButton>(rec).onPressed, isNull);
    await shot(t, '2-done-dialog');
    await t.tap(find.byKey(const ValueKey('wish-done-date')));
    await t.pumpAndSettle();
    // Offered: the date of its last photo.
    expect(find.text('Date of its last photo (01.12.2026)'), findsOneWidget);
    await t.tap(find.text('Date of its last photo (01.12.2026)'));
    await t.pumpAndSettle();
    await shot(t, '3-done-dialog-dated');
    await t.tap(rec);
    await t.pumpAndSettle();
    await t.runAsync(settleDown);
    await t.pumpAndSettle();
    final w = st.wishOf('m').single;
    expect(w.status, 'Done');
    final j = st.jobsOf('m').firstWhere((j) => j.id != 'old');
    expect(w.job, j.id);
    expect(j.tarih, '2026-12-01');
    expect(j.title, 'Engine bay paint');
    expect(j.photos, ['ph1', 'ph2']);
    expect(j.type, CostType.restoration, reason: 'as the car\'s other jobs');
    expect(j.note, contains('SEM satin black'));
  });

  testWidgets('Done in the editor: Only tick Done makes no Work done', (
    t,
  ) async {
    final st = await setUp(t);
    await open(
      t,
      st,
      WishEditor(car: st.car('m')!, item: st.wishOf('m').single),
    );
    await t.scrollUntilVisible(
      find.text('Done'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(find.text('Done'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.text('Record it as Work done too?'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('wish-done-only')));
    await t.pumpAndSettle();
    await t.runAsync(settleDown);
    expect(st.wishOf('m').single.status, 'Done');
    expect(st.wishOf('m').single.job, '');
    expect(st.jobsOf('m').length, 1);
  });

  testWidgets('deleting a photo takes it off the wishlist item', (t) async {
    final st = await setUp(t);
    await t.runAsync(() async {
      await st.deletePhotos('m', ['ph1']);
      await settleDown();
    });
    expect(st.wishOf('m').single.photos, ['ph2']);
  });
}
