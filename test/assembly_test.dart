// Assemblies (owner 2026-12-15): the Tuff Stuff alternator is on the SBF
// 302 V8, which is in stock and goes into the Mustang soon; the V6 comes
// out with its own alternator and belts. A part fitted onto an engine is
// not a spare, moves with the engine, and each part can be given its own
// fate when the engine comes off. Screens: SHOTS=1 flutter test
// test/assembly_test.dart --update-goldens.

import 'dart:io' show Directory;

import 'package:carprojects/assembly.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/part_history.dart';
import 'package:carprojects/screens/inventory.dart'
    show CarPartsView, ItemPage, takeOffChoices;
import 'package:carprojects/screens/jobs.dart' show JobEditor;
import 'package:carprojects/screens/build_sheet.dart' show PhotoTile;
import 'package:carprojects/store.dart';
import 'package:carprojects/sync.dart' show SyncState;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'parts_first_test.dart' show loadFonts, shots, tapIn;
import 'stage3_test.dart'
    show carDoc, col, fit, garage, item, job, jobData, settleDown;

Item it(String id, Map<String, dynamic> m) => Item(id, m);

/// The Mustang ('m') with its V6 fitted (alternator and belt on it) and
/// the SBF 302 V8 in stock with the Tuff Stuff alternator next to it.
Future<(FakeFirebaseFirestore, Store)> mustang() async {
  final (db, st) = await garage();
  final inv = col(db, 'inventory');
  await inv.doc('v6').set({
    'name': '2.8 Cologne V6',
    'state': 'Fitted',
    'carId': 'm',
    'createdAt': '2026-01-01',
  });
  for (final (id, name) in [
    ('alt6', 'Motorcraft alternator'),
    ('belt', 'V-belt'),
  ]) {
    await inv.doc(id).set({
      'name': name,
      'state': 'Fitted',
      'carId': 'm',
      'on': 'v6',
      'createdAt': '2026-01-01',
    });
  }
  await inv.doc('v8').set({
    'name': 'SBF 302 V8',
    'state': 'In stock',
    'carId': 'm',
    'createdAt': '2026-02-01',
  });
  await inv.doc('alt').set({
    'name': 'Alternator Ford O.E. (Tuff Stuff 7078NF6G)',
    'partNo': '7078NF6G',
    'state': 'In stock',
    'carId': 'm',
    'location': 'SBF 302',
    'createdAt': '2024-10-29',
  });
  await settleDown();
  return (db, st);
}

void main() {
  group('rules', () {
    final engine = it('e', {'name': 'Engine', 'state': 'In stock'});
    final alt = it('a', {'name': 'Alternator', 'state': 'Fitted', 'on': 'e'});
    final pulley = it('p', {'name': 'Pulley', 'state': 'Fitted', 'on': 'a'});
    final all = [engine, alt, pulley];
    final byId = {for (final i in all) i.id: i};

    test('parts on an engine, nearest first', () {
      expect(partsOn('e', all).map((i) => i.id), ['a']);
      expect(allPartsOn('e', all).map((x) => (x.$1.id, x.$2)), [
        ('a', 'e'),
        ('p', 'a'),
      ]);
    });

    test('on the car only while the engine is', () {
      expect(onCarNow(alt, byId), isFalse);
      final fitted = it('e', {
        'name': 'Engine',
        'state': 'Fitted',
        'carId': 'm',
      });
      final on = {...byId, 'e': fitted};
      expect(onCarNow(alt, on), isTrue);
      expect(onCarNow(pulley, on), isTrue);
    });

    test('no loops, nothing onto a sold part', () {
      expect(whyNotFitOn(engine, pulley, all), contains('is fitted on'));
      expect(whyNotFitOn(engine, engine, all), isNotEmpty);
      final sold = it('s', {'name': 'Old engine', 'state': 'Sold'});
      expect(whyNotFitOn(alt, sold, all), contains('sold'));
    });

    test('a loop in the data does not hang', () {
      final x = it('x', {'name': 'X', 'state': 'Fitted', 'on': 'y'});
      final y = it('y', {'name': 'Y', 'state': 'Fitted', 'on': 'x'});
      expect(onCarNow(x, {'x': x, 'y': y}), isFalse);
      expect(allPartsOn('x', [x, y]).length, 1);
    });

    test('parts go the way of the engine', () {
      expect(carriedState('In stock', '', 'e').state, 'Fitted');
      expect(carriedState('Sold', 'm', 'e').state, 'Sold');
      final h = [
        partEvent(id: '1', act: 'fitted', date: '2026-12-15', on: 'e'),
        carriedEvent(
          id: '2',
          date: '2026-12-20',
          state: 'Fitted',
          car: 'm',
          onId: 'e',
          note: 'Went on Mustang with Engine',
        ),
      ];
      final s = currentState(h).state!;
      expect((s.state, s.car, s.on), ('Fitted', 'm', 'e'));
      // Taking it off the engine clears the link.
      final off = currentState([
        ...h,
        partEvent(
          id: '3',
          act: 'removed',
          date: '2026-12-21',
          car: 'm',
          state: 'In stock',
        ),
      ]).state!;
      expect((off.state, off.on), ('In stock', ''));
    });
  });

  group('store', () {
    test(
      'alternator onto the V8 in stock: not a spare, not on the car',
      () async {
        final (db, st) = await mustang();
        final s = await st.fitItemOn(st.item('alt')!, st.item('v8')!);
        expect(s, isNot(SyncState.failed));
        await settleDown();
        final alt = await item(db, 'alt');
        expect((alt.state, alt.on, alt.carId), ('Fitted', 'v8', 'm'));
        expect(alt.inStock, isFalse);
        expect(alt.history.last['on'], 'v8');
        final byId = {for (final i in st.items) i.id: i};
        expect(onCarNow(st.item('alt')!, byId), isFalse);
        expect(onCarNow(st.item('alt6')!, byId), isTrue);
        // Taken off lists what is really on the car.
        final off = takeOffChoices(
          st,
          st.car('m')!,
        ).map((o) => o.item?.id).toSet();
        expect(off, containsAll(['v6', 'alt6', 'belt']));
        expect(off.contains('alt'), isFalse);
      },
    );

    test(
      'engine swap in Work done: V8 in with its alternator, V6 out',
      () async {
        final (db, st) = await mustang();
        await st.fitItemOn(st.item('alt')!, st.item('v8')!);
        await settleDown();
        final a = await st.saveJobAllocated(
          'm',
          job('Engine swap', '2027-03-01', [
            fit('p1', 'v8', ''),
            {
              'e': 'p2',
              'act': 'removed',
              'item': 'v6',
              'fate': 'spare',
              'with': {'alt6': 'kept'},
            },
          ]),
        );
        expect(a.ok, isTrue, reason: a.message);
        await settleDown();

        final v8 = await item(db, 'v8');
        final alt = await item(db, 'alt');
        expect((v8.state, v8.carId), ('Fitted', 'm'));
        expect((alt.state, alt.carId, alt.on), ('Fitted', 'm', 'v8'));
        expect(alt.history.last['act'], 'carried');
        expect(alt.history.last['note'], contains('with SBF 302 V8'));
        final byId = {for (final i in st.items) i.id: i};
        expect(onCarNow(st.item('alt')!, byId), isTrue);

        // V6 to the workshop as a spare; its belt goes with it, its
        // alternator was kept for the car on its own.
        final v6 = await item(db, 'v6');
        final belt = await item(db, 'belt');
        final alt6 = await item(db, 'alt6');
        expect((v6.state, v6.carId), ('In stock', ''));
        expect((belt.state, belt.carId, belt.on), ('Fitted', '', 'v6'));
        expect(
          belt.history.last['note'],
          'In the workshop with 2.8 Cologne V6',
        );
        expect((alt6.state, alt6.carId, alt6.on), ('Removed', 'm', ''));
        expect(onCarNow(st.item('belt')!, byId), isFalse);

        // Undo the record: everything back where it was.
        final id = (await carDoc(
          db,
          'm',
        ).collection('jobs').get()).docs.single.id;
        final data = await jobData(db, 'm', id);
        final b = await st.saveJobAllocated('m', {
          ...data,
          'parts': [],
        }, id: id);
        expect(b.ok, isTrue, reason: b.message);
        await settleDown();
        final alt2 = await item(db, 'alt');
        final belt2 = await item(db, 'belt');
        final alt62 = await item(db, 'alt6');
        final v82 = await item(db, 'v8');
        expect((v82.state, v82.carId), ('In stock', 'm'));
        expect((alt2.state, alt2.on), ('Fitted', 'v8'));
        expect((belt2.state, belt2.carId, belt2.on), ('Fitted', 'm', 'v6'));
        expect((alt62.state, alt62.carId, alt62.on), ('Fitted', 'm', 'v6'));
      },
    );

    test('V6 sold: the parts on it are sold with it', () async {
      final (db, st) = await mustang();
      final a = await st.saveJobAllocated(
        'm',
        job('V6 out', '2027-03-01', [
          {'e': 'p1', 'act': 'removed', 'item': 'v6', 'fate': 'sold'},
        ]),
      );
      expect(a.ok, isTrue, reason: a.message);
      await settleDown();
      final belt = await item(db, 'belt');
      expect((belt.state, belt.on), ('Sold', 'v6'));
      expect(belt.history.last['note'], 'Sold with 2.8 Cologne V6');
    });

    test('a part on an engine cannot be fitted to the car directly', () async {
      final (_, st) = await mustang();
      final a = await st.saveJobAllocated(
        'm',
        job('Belt', '2027-03-01', [fit('p1', 'belt', 'mtrim')]),
      );
      expect(a.ok, isFalse);
      expect(a.message, contains('V-belt is fitted'), reason: a.message);
    });

    test('a Work done can record a part where it is, on the engine '
        '(owner 2026-12-24)', () async {
      final (db, st) = await mustang();
      final a = await st.saveJobAllocated(
        'm',
        job('Belt', '2027-03-01', [fit('p1', 'belt', '')]),
      );
      expect(a.ok, isTrue, reason: a.message);
      await settleDown();
      final belt = await item(db, 'belt');
      expect((belt.state, belt.on), ('Fitted', 'v6'));
    });

    test('by hand: engine off the car takes its parts along', () async {
      final (db, st) = await mustang();
      await st.unfitItem(st.item('v6')!, state: 'In stock', toWorkshop: true);
      await settleDown();
      final belt = await item(db, 'belt');
      expect((belt.state, belt.carId, belt.on), ('Fitted', '', 'v6'));
      expect(belt.history.last['act'], 'carried');
    });

    test('an engine with parts on it is not deleted', () async {
      final (_, st) = await mustang();
      final why = await st.deleteItemChecked(st.item('v6')!);
      expect(why.single, contains('2 part(s) are fitted on it'));
    });
  });

  group('screens', () {
    Future<Store> open(WidgetTester t, Widget Function(Store) page) async {
      if (shots) await t.runAsync(loadFonts);
      t.view.physicalSize = const Size(1236, 2700);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      late Store st;
      await t.runAsync(() async {
        final (_, s) = await mustang();
        st = s;
      });
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          builder: (c, child) => StoreScope(store: st, child: child!),
          home: Builder(
            builder: (c) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () =>
                      Navigator.of(c)
                          .push(MaterialPageRoute(builder: (_) => page(st))),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      return st;
    }

    Future<void> shot(WidgetTester t, String name) async {
      if (!shots) return;
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/assembly/$name.png'),
      );
    }

    Future<void> settle(WidgetTester t) async {
      await t.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await settleDown();
      });
      await t.pumpAndSettle();
    }

    testWidgets('alternator page: fit it onto the V8', (t) async {
      final st = await open(t, (s) => ItemPage(item: s.item('alt')));
      await t.scrollUntilVisible(
        find.byKey(const ValueKey('fit-onto-part')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      await shot(t, '0-alternator-page');
      await t.tap(find.byKey(const ValueKey('fit-onto-part')));
      await t.pumpAndSettle();
      expect(find.text('Fitted onto which part?'), findsOneWidget);
      await t.enterText(find.byType(TextField).last, '302');
      await t.pumpAndSettle();
      await shot(t, '1-pick-engine');
      await t.tap(find.text('SBF 302 V8').last);
      await t.pumpAndSettle();
      // When? (owner 2026-12-15: never silently today.)
      expect(find.text('When was it fitted?'), findsOneWidget);
      await t.tap(find.textContaining('Today ('));
      await settle(t);
      expect(st.item('alt')!.on, 'v8');
      // The V8's page lists it.
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          builder: (c, child) => StoreScope(store: st, child: child!),
          home: ItemPage(item: st.item('v8')),
        ),
      );
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.text('PARTS ON IT (1)'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.scrollUntilVisible(
        find.byKey(const ValueKey('fit-part-onto-this')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      expect(
        find.text('Alternator Ford O.E. (Tuff Stuff 7078NF6G)'),
        findsOneWidget,
      );
      expect(find.textContaining('Not spares'), findsOneWidget);
      await shot(t, '2-engine-page');
      // Not counted on the car, not a spare.
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          builder: (c, child) => StoreScope(store: st, child: child!),
          home: Scaffold(body: CarPartsView(car: st.car('m')!)),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('On the car (3)'), findsOneWidget);
      expect(find.textContaining('Spares ('), findsOneWidget);
      expect(
        find.text('Alternator Ford O.E. (Tuff Stuff 7078NF6G)'),
        findsNothing,
      );
    });

    testWidgets('Work done: V6 taken off lists the parts on it', (t) async {
      final st = await open(t, (s) => JobEditor(car: s.car('m')!));
      await tapIn(t, find.byKey(const ValueKey('uses-taken-off')));
      await t.pumpAndSettle();
      await t.tap(find.text('2.8 Cologne V6').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Keep as spare').last);
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.textContaining('Parts on 2.8 Cologne V6 (2)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.textContaining('Parts on 2.8 Cologne V6 (2)'),
        findsOneWidget,
      );
      expect(find.text('Stays on 2.8 Cologne V6'), findsNWidgets(2));
      await tapIn(
        t,
        find.descendant(
          of: find.byKey(const ValueKey('on-alt6')),
          matching: find.text('Kept for this car'),
        ),
      );
      await t.pumpAndSettle();
      await tapIn(t, find.textContaining('Parts on 2.8 Cologne V6'));
      await shot(t, '3-v6-taken-off');
      expect(st.item('v6'), isNotNull);
    });

    testWidgets('spare page: add a photo straight onto the spare', (t) async {
      // Photo tiles cache their image in a temp folder.
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => Directory.systemTemp.path,
      );
      final st = await open(t, (s) => ItemPage(item: s.item('alt')));
      await t.runAsync(() async {
        st.saveDoc(st.photosRef('m'), {
          'url': '',
          'thumb': '',
          'role': 'Condition',
          'tarih': '2026-12-17',
          'system': '',
          'caption': '',
          'items': <String>[],
        });
        await settleDown();
      });
      await t.pumpAndSettle();
      expect(st.photosOf('m').single.inInbox, isTrue);
      await t.scrollUntilVisible(
        find.byKey(const Key('add-spare-photo')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      expect(find.text('PHOTOS (0)'), findsOneWidget);
      await shot(t, '4-spare-add-photo');
      await t.tap(find.byKey(const Key('add-spare-photo')));
      await t.pumpAndSettle();
      expect(find.text('Take a photo'), findsOneWidget);
      expect(find.text('Choose from phone gallery'), findsOneWidget);
      await shot(t, '5-spare-photo-choices');
      await t.tap(find.byKey(const Key('spare-from-inbox')));
      await t.pumpAndSettle();
      expect(find.textContaining('Add photos: Alternator'), findsOneWidget);
      await t.tap(find.byType(PhotoTile).first);
      await settle(t);
      final ph = st.photosOf('m').single;
      expect(ph.parts, ['alt']);
      expect(ph.items, isEmpty);
      expect(ph.inInbox, isFalse);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      await shot(t, '6-spare-photo-tagged');
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.text('PHOTOS (1)'), findsOneWidget);
    });
  });
}
