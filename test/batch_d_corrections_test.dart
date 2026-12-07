// Batch D corrections (board review of v0.22.0: BD-01, BD-02, BD-03).
// In-memory data only.
import 'package:carprojects/models.dart';
import 'package:carprojects/screens/build_sheet.dart';
import 'package:carprojects/screens/inventory.dart';
import 'package:carprojects/screens/review_strip.dart';
import 'package:carprojects/reconcile.dart';
import 'package:carprojects/screens/showcase.dart';
import 'package:carprojects/store.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> show(WidgetTester t, Store st, Widget page) async {
  await t.binding.setSurfaceSize(const Size(420, 2400));
  await t.pumpWidget(
    StoreScope(
      store: st,
      child: MaterialApp(home: page),
    ),
  );
  await t.pump();
}

void main() {
  group('BD-01 unlinked purchases filtered by car id, not title', () {
    Store twins() {
      final st = Store('u', db: FakeFirebaseFirestore());
      st.carsLoaded = true;
      st.cars = [
        Car('a', {'name': 'Mustang II'}),
        Car('b', {'name': 'Mustang II'}),
      ];
      st.costs['a'] = [
        Cost('c1', {'item': 'Mega fuse 175A', 'tutar': 10.53, 'pb': 'USD'}),
      ];
      st.costs['b'] = [
        Cost('c2', {'item': 'Ignition coil', 'tutar': 40, 'pb': 'USD'}),
      ];
      return st;
    }

    test('the review card opens the list by the car id', () {
      final st = twins();
      final page = reviewPageOf(ReviewKind.purchases, st.cars.last);
      expect((page as UnlinkedPurchasesPage).carId, 'b');
    });

    testWidgets('two cars with the same title: only the picked car', (t) async {
      final st = twins();
      expect(st.cars.first.title, st.cars.last.title);
      await show(t, st, const UnlinkedPurchasesPage(carId: 'b'));
      expect(t.takeException(), isNull);
      expect(find.textContaining('Ignition coil'), findsOneWidget);
      expect(find.textContaining('Mega fuse'), findsNothing);
      // Both chips carry the same label; only one is picked.
      final chips = t
          .widgetList<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Mustang II'))
          .toList();
      expect(chips.length, 2);
      expect(chips.where((c) => c.selected).length, 1);
      // All shows both.
      await t.tap(find.widgetWithText(ChoiceChip, 'All'));
      await t.pump();
      expect(find.textContaining('Mega fuse'), findsOneWidget);
      expect(find.textContaining('Ignition coil'), findsOneWidget);
    });
  });

  test('BD-02 warning: fields never displayed, content not redacted', () {
    final w = presentationWarning(0);
    expect(w, contains('registration (plate) and VIN fields'));
    expect(w, contains('never displayed'));
    expect(w, contains('not automatically'));
    expect(w, contains('redacted'));
    expect(w, contains('Nothing is blurred'));
  });

  group('BD-03 an older copy never overwrites the presentation choice', () {
    CarPhoto photo({bool leaveOut = false}) => CarPhoto('ph', {
      'url': 'https://x/ph.jpg',
      'role': 'Before',
      'tarih': '2025-01-01',
      'caption': 'Engine bay',
      'items': ['b1'],
      'leaveOut': ?(leaveOut ? true : null),
    });

    Future<(FakeFirebaseFirestore, Store)> setUp() async {
      final db = FakeFirebaseFirestore();
      final st = Store('u', db: db)
        ..carsLoaded = true
        ..cars = [
          Car('p', {'name': '997'}),
        ];
      return (db, st);
    }

    const path = 'users/u/garage/p/photos/ph';

    testWidgets('left out on another device, then an unrelated edit here', (
      t,
    ) async {
      final (db, st) = await setUp();
      final stale = photo(); // this device still has leaveOut off
      // The other device has since switched it on.
      await db.doc(path).set({...photoData(stale), 'leaveOut': true});
      await show(t, st, PhotoPage(car: st.cars.first, photo: stale));
      await t.enterText(find.widgetWithText(TextField, 'Caption'), 'Engine');
      await t.ensureVisible(find.text('Save'));
      await t.tap(find.text('Save'));
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      final d = (await t.runAsync(() => db.doc(path).get()))!.data()!;
      expect(d['caption'], 'Engine', reason: 'the edit is saved');
      expect(d['leaveOut'], isTrue, reason: 'the newer choice is kept');
      final notes = (await t.runAsync(
        () => db.collection('users/u/garage/p/notes').get(),
      ))!;
      expect(notes.docs, isEmpty, reason: 'no switch change made here');
    });

    testWidgets('put back on another device, then an unrelated edit here', (
      t,
    ) async {
      final (db, st) = await setUp();
      final stale = photo(leaveOut: true);
      await db.doc(path).set(photoData(photo())); // switched off elsewhere
      await show(t, st, PhotoPage(car: st.cars.first, photo: stale));
      await t.enterText(find.widgetWithText(TextField, 'Caption'), 'Engine');
      await t.ensureVisible(find.text('Save'));
      await t.tap(find.text('Save'));
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      final d = (await t.runAsync(() => db.doc(path).get()))!.data()!;
      expect(d['caption'], 'Engine');
      expect(d.containsKey('leaveOut'), isFalse);
    });

    testWidgets('the switch itself still writes when changed here', (t) async {
      final (db, st) = await setUp();
      final p = photo();
      await db.doc(path).set(photoData(p));
      await show(t, st, PhotoPage(car: st.cars.first, photo: p));
      await t.tap(find.text('Leave out of presentation'));
      await t.pump();
      await t.ensureVisible(find.text('Save'));
      await t.tap(find.text('Save'));
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      final d = (await t.runAsync(() => db.doc(path).get()))!.data()!;
      expect(d['leaveOut'], isTrue);
      expect(d['items'], ['b1'], reason: 'relationships kept');
    });

    test('tagging or untagging a part writes only the tags', () async {
      final (db, st) = await setUp();
      await db.doc(path).set({...photoData(photo()), 'leaveOut': true});
      st.updatePhoto('p', 'ph', {
        'items': ['b1', 'b2'],
      });
      await Future<void>.delayed(Duration.zero);
      final d = (await db.doc(path).get()).data()!;
      expect(d['items'], ['b1', 'b2']);
      expect(d['leaveOut'], isTrue);
      expect(d['caption'], 'Engine bay');
      expect(d['url'], 'https://x/ph.jpg');
    });
  });

  test('spec: older photos without the field behave as before', () {
    final st = Store('u', db: FakeFirebaseFirestore())
      ..carsLoaded = true
      ..cars = [
        Car('p', {'name': '997'}),
      ];
    st.build['p'] = [
      BuildItem('b1', {'name': 'AOS', 'system': 'Engine'}),
    ];
    // Stored before v0.22.0: no leaveOut key at all.
    Map<String, dynamic> old(String role, String d) => {
      'url': 'https://x/$role.jpg',
      'role': role,
      'tarih': d,
      'system': 'Engine',
      'items': ['b1'],
    };
    st.photos['p'] = [
      CarPhoto('b', old('Before', '2024-01-01')),
      CarPhoto('a', old('After', '2025-01-01')),
    ];
    expect(st.photosOf('p').any((p) => p.leaveOut), isFalse);
    expect(photoData(st.photosOf('p').first).containsKey('leaveOut'), isFalse);
    List<String?> ids(bool pres) => [
      for (final x in showcaseOf(
        st,
        st.cars.single,
        presentation: pres,
      ).values.expand((x) => x))
        '${x.before?.id}/${x.after?.id}',
    ];
    expect(ids(true), ids(false));
    expect(ids(true), ['b/a']);
  });
}
