// A car's photo gallery with hundreds of photos (owner 2026-12-12: 500+
// Mustang photos): grouped by month and day taken, a handle to drag
// through months, a To sort list (v0.31.0: the default, sorted ones drop
// out), and several photos chosen at once to link to a Work done or a part,
// set purpose, system or words, mark Done, date or delete. With SHOTS=1 it also
// writes screenshots (flutter test --update-goldens test/gallery_test.dart).
import 'package:carprojects/net_photo.dart';
import 'package:carprojects/screens/build_sheet.dart' show PhotoTile;
import 'package:carprojects/screens/photos_tab.dart';
import 'package:carprojects/store.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'parts_first_test.dart' as pf;
import 'parts_first_test.dart' show shots;
import 'stage3_test.dart' show carDoc, garage, settleDown;

const _tints = [
  Color(0xFF5B6470),
  Color(0xFF7A5A3A),
  Color(0xFF3F5E4A),
  Color(0xFF6B3B3B),
  Color(0xFF41506B),
  Color(0xFF8A7B5C),
];

/// 90 Mustang photos over three months, a Work done job showing two of
/// them and one tagged with the door trim.
Future<(FakeFirebaseFirestore, Store)> _mustang(WidgetTester t) async {
  if (shots) await t.runAsync(pf.loadFonts);
  t.view.physicalSize = const Size(1236, 2700); // a phone, 412 x 900
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  NetPhoto.debugBuilder = (url, fit) {
    final n = int.tryParse(RegExp(r'(\d+)').firstMatch(url)?[1] ?? '') ?? 0;
    return ColoredBox(
      color: _tints[n % _tints.length],
      child: Center(
        child: Icon(
          [Icons.directions_car, Icons.build, Icons.settings][n % 3],
          color: Colors.white24,
          size: 36,
        ),
      ),
    );
  };
  addTearDown(() => NetPhoto.debugBuilder = null);
  late FakeFirebaseFirestore db;
  late Store st;
  await t.runAsync(() async {
    final (d, s) = await garage();
    db = d;
    st = s;
    final photos = carDoc(db, 'm').collection('photos');
    for (var i = 0; i < 90; i++) {
      // 30 a month: October, September, August 2025, three per day.
      final month = 10 - i ~/ 30;
      final day = 28 - (i % 30) ~/ 3 * 2;
      await photos.doc('ph$i').set({
        'url': 'https://x/$i.jpg',
        'thumb': 'https://x/$i.jpg',
        'tarih': '2026-12-12',
        'taken':
            '2025-${month.toString().padLeft(2, '0')}-'
            '${day.toString().padLeft(2, '0')}',
        if (i == 5) 'items': ['mtrim'],
      });
    }
    await carDoc(db, 'm').collection('jobs').doc('paint').set({
      'title': 'Engine bay paint',
      'tarih': '2025-10-28',
      'photos': ['ph0', 'ph1'],
    });
    await settleDown();
  });
  expect(st.photosOf('m'), hasLength(90));
  return (db, st);
}

Future<void> _open(WidgetTester t, Store st) async {
  final car = st.cars.firstWhere((c) => c.id == 'm');
  await t.pumpWidget(
    StoreScope(
      store: st,
      child: MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
        home: Scaffold(
          appBar: AppBar(title: Text('${car.title} · Photos')),
          body: PhotosTab(car: car),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () {},
            icon: const Icon(Icons.add),
            label: const Text('Add'),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> _shot(WidgetTester t, String name) async {
  if (!shots) return;
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('shots/gallery/$name.png'),
  );
}

Future<void> _sync(WidgetTester t) async {
  await t.runAsync(settleDown);
  await t.pumpAndSettle();
}

Future<Map<String, dynamic>> _job(FakeFirebaseFirestore db) async =>
    (await carDoc(db, 'm').collection('jobs').doc('paint').get()).data()!;

void main() {
  testWidgets('opens on To sort; linked ones are Done; All ticks them', (
    t,
  ) async {
    final (_, st) = await _mustang(t);
    await _open(t, st);
    // Two in a Work done, one on a part: 87 still to sort, shown first.
    expect(find.text('To sort 87'), findsOneWidget);
    expect(find.text('Done 3'), findsOneWidget);
    expect(find.text('All 90'), findsOneWidget);
    expect(find.text('OCTOBER 2025 (27)'), findsOneWidget);
    expect(find.byKey(const ValueKey('photo-tile-ph0')), findsNothing);
    expect(find.byKey(const ValueKey('photo-tile-ph5')), findsNothing);
    expect(find.byKey(const ValueKey('photo-tile-ph2')), findsOneWidget);
    await _shot(t, '1-to-sort');
    await t.tap(find.byKey(const ValueKey('photo-view-done')));
    await t.pumpAndSettle();
    expect(find.text('OCTOBER 2025 (3)'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('photo-view-all')));
    await t.pumpAndSettle();
    expect(find.text('OCTOBER 2025 (30)'), findsOneWidget);
    expect(find.text('Tue 28 Oct · 3'), findsOneWidget);
    // Done ones carry a green tick in All.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('photo-tile-ph0')),
        matching: find.byIcon(Icons.check_circle),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('photo-tile-ph2')),
        matching: find.byIcon(Icons.check_circle),
      ),
      findsNothing,
    );
    await _shot(t, '6-all-ticked');
  });

  testWidgets('purpose, system and words for many, then Done; undo', (t) async {
    final (db, st) = await _mustang(t);
    await _open(t, st);
    await t.longPress(find.byKey(const ValueKey('photo-tile-ph2')));
    await t.pumpAndSettle();
    await t.tap(
      find.byKey(const ValueKey('photo-day-October 2025-2025-10-26')),
    );
    await t.pumpAndSettle();
    expect(find.text('3 chosen'), findsOneWidget);
    await _shot(t, '7-choose-bar');

    await t.tap(find.byKey(const ValueKey('photo-pick-role')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('photo-role-Part number')));
    await _sync(t);
    // Tags keep the photos chosen and in To sort.
    expect(find.text('3 chosen'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('photo-pick-system')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('photo-system-Engine')));
    await _sync(t);

    await t.tap(find.byKey(const ValueKey('photo-pick-words')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'V6');
    await t.tap(find.text('OK'));
    await _sync(t);
    // Twice adds it once.
    await t.tap(find.byKey(const ValueKey('photo-pick-words')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'v6');
    await t.tap(find.text('OK'));
    await _sync(t);
    for (final id in ['ph2', 'ph3', 'ph4']) {
      final d = (await t.runAsync(
        () => carDoc(db, 'm').collection('photos').doc(id).get(),
      ))!.data()!;
      expect(d['role'], 'Part number');
      expect(d['system'], 'Engine');
      expect(d['note'], 'V6');
    }
    expect(find.text('To sort 87'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('photo-pick-done')));
    await _sync(t);
    expect(find.byKey(const ValueKey('photo-pick-bar')), findsNothing);
    expect(find.text('To sort 84'), findsOneWidget);
    expect(find.text('Done 6'), findsOneWidget);
    expect(find.byKey(const ValueKey('photo-tile-ph3')), findsNothing);

    // Search finds them by the words.
    await t.tap(find.byKey(const ValueKey('photo-view-all')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'v6');
    await t.pumpAndSettle();
    expect(find.byType(PhotoTile), findsNWidgets(3));

    // Back to sort: the button says so when all chosen are marked Done.
    await t.longPress(find.byKey(const ValueKey('photo-tile-ph3')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('photo-pick-done')), findsNothing);
    await t.tap(find.byKey(const ValueKey('photo-pick-undone')));
    await _sync(t);
    expect(find.text('To sort 85'), findsOneWidget);
  });

  testWidgets('choose a day and a photo, link them to Work done', (t) async {
    final (db, st) = await _mustang(t);
    await _open(t, st);
    await t.tap(find.byKey(const ValueKey('photo-unsorted')));
    await t.pumpAndSettle();
    // A long press starts choosing.
    await t.longPress(find.byKey(const ValueKey('photo-tile-ph2')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('photo-pick-bar')), findsOneWidget);
    expect(find.text('1 chosen'), findsOneWidget);
    // Tapping a day's header takes the whole day.
    await t.tap(
      find.byKey(const ValueKey('photo-day-October 2025-2025-10-26')),
    );
    await t.pumpAndSettle();
    // ph3 and ph4 (ph5 is on a part, so not in Unsorted).
    expect(find.text('3 chosen'), findsOneWidget);
    await _shot(t, '2-choosing');
    await t.tap(find.byKey(const ValueKey('photo-pick-job')));
    await t.pumpAndSettle();
    await _shot(t, '3-which-work-done');
    await t.tap(find.byKey(const ValueKey('pick-job-paint')));
    await _sync(t);
    expect(
      (await t.runAsync(() => _job(db)))!['photos'],
      unorderedEquals(['ph0', 'ph1', 'ph2', 'ph3', 'ph4']),
    );
    // Linked: no longer unsorted, choosing ends.
    expect(find.byKey(const ValueKey('photo-pick-bar')), findsNothing);
    expect(find.text('To sort 84'), findsOneWidget);
    expect(find.byKey(const ValueKey('photo-tile-ph3')), findsNothing);
  });

  testWidgets('choose several, link to a part, set the date, delete', (
    t,
  ) async {
    final (db, st) = await _mustang(t);
    await _open(t, st);
    await t.tap(find.byKey(const ValueKey('photo-view-all')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('photo-pick-start')));
    await t.pumpAndSettle();
    expect(find.text('Tap photos to choose'), findsOneWidget);
    for (final id in ['ph0', 'ph6', 'ph7']) {
      // The two-row choose bar pushes the grid down: scroll to each.
      await t.ensureVisible(find.byKey(ValueKey('photo-tile-$id')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(ValueKey('photo-tile-$id')));
    }
    await t.pumpAndSettle();
    expect(find.text('3 chosen'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('photo-pick-part')));
    await t.pumpAndSettle();
    await t.tap(find.text('Door trim'));
    await _sync(t);
    final p6 = await t.runAsync(
      () => carDoc(db, 'm').collection('photos').doc('ph6').get(),
    );
    expect(p6!.data()!['items'], ['mtrim']);

    // Choose again and date them.
    await t.drag(find.byType(CustomScrollView), const Offset(0, 3000));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('photo-pick-start')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('photo-tile-ph7')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('photo-tile-ph6')));
    await t.tap(find.byKey(const ValueKey('photo-tile-ph7')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('photo-pick-date')));
    await t.pumpAndSettle();
    await t.tap(find.text('Year only…'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, '1974');
    await t.tap(find.text('OK'));
    await _sync(t);
    expect(
      st.photosOf('m').where((p) => p.taken == '1974').map((p) => p.id),
      unorderedEquals(['ph6', 'ph7']),
    );

    // Delete two, one of them in the Work done: it drops out there too.
    await t.drag(find.byType(CustomScrollView), const Offset(0, 3000));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('photo-pick-start')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('photo-tile-ph0')));
    await t.tap(find.byKey(const ValueKey('photo-tile-ph2')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('photo-pick-delete')));
    await t.pumpAndSettle();
    expect(find.text('Delete 2 photos?'), findsOneWidget);
    expect(find.textContaining('1 Work done job'), findsOneWidget);
    await _shot(t, '4-delete');
    await t.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Delete'),
      ),
    );
    await _sync(t);
    expect(st.photosOf('m'), hasLength(88));
    expect((await t.runAsync(() => _job(db)))!['photos'], ['ph1']);
  });

  testWidgets('drag the handle: jumps through months and shows which', (
    t,
  ) async {
    final (_, st) = await _mustang(t);
    await _open(t, st);
    final handle = find.byKey(const ValueKey('photo-fast-scroll'));
    // At the top the handle stays out of the way; it shows once scrolled.
    expect(handle, findsNothing);
    await t.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await t.pumpAndSettle();
    expect(handle, findsOneWidget);
    final g = await t.startGesture(t.getCenter(handle));
    await g.moveBy(const Offset(0, 20));
    await t.pump();
    await g.moveBy(const Offset(0, 380));
    await t.pump();
    expect(find.byKey(const ValueKey('photo-scroll-label')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('photo-scroll-label')),
        matching: find.text('September 2025'),
      ),
      findsOneWidget,
    );
    await _shot(t, '5-fast-scroll');
    await g.up();
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('photo-scroll-label')), findsNothing);
  });
}
