// Photos under a Work done record (owner 2026-12-11).
import 'package:carprojects/models.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:carprojects/screens/build_sheet.dart' show PhotoPage;
import 'package:carprojects/screens/jobs.dart' show JobEditor;
import 'package:carprojects/store.dart';
import 'package:carprojects/widgets.dart' show pickHistDate;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'stage3_test.dart' show carDoc, garage, settleDown;

void main() {
  test('a job reads its photo ids', () {
    expect(
      Job('j', {
        'title': 'x',
        'photos': ['a', 'b'],
      }).photos,
      ['a', 'b'],
    );
    expect(Job('j', {'title': 'x'}).photos, isEmpty);
  });

  testWidgets('link car photos to Work done, take one off, save', (t) async {
    t.view.physicalSize = const Size(1236, 3600);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    late Store st;
    await t.runAsync(() async {
      final (db, s) = await garage();
      st = s;
      final ph = carDoc(db, 'p').collection('photos');
      for (final (id, d) in [
        ('ph1', '2026-10-01'),
        ('ph2', '2026-10-05'),
        ('ph3', '2026-10-07'),
      ]) {
        await ph.doc(id).set({
          'url': 'https://x/$id.jpg',
          'thumb': 'https://x/${id}_t.jpg',
          'role': 'During',
          'tarih': d,
        });
      }
      await carDoc(db, 'p').collection('jobs').doc('cal').set({
        'tarih': '2026-10-07',
        'title': 'Brake calipers refinished',
        'type': 'restoration',
        'photos': ['ph1'],
      });
      await settleDown();
    });
    final job = st.jobsOf('p').single;
    expect(job.photos, ['ph1']);
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(
      StoreScope(
        store: st,
        child: MaterialApp(
          navigatorKey: nav,
          home: const Scaffold(body: SizedBox()),
        ),
      ),
    );
    nav.currentState!.push(
      MaterialPageRoute(
        builder: (_) => StoreScope(
          store: st,
          child: JobEditor(car: st.car('p')!, job: job),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('PHOTOS'), findsOneWidget);
    expect(find.byKey(const ValueKey('job-photo-ph1')), findsOneWidget);

    // Add from the car's photos: the linked one is not offered again.
    await t.tap(find.byKey(const ValueKey('job-photos-add')));
    await t.pumpAndSettle();
    expect(find.text('Take photo'), findsOneWidget);
    expect(find.text('From phone gallery'), findsOneWidget);
    await t.tap(find.text('Choose from car photos'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('pick-ph1')), findsNothing);
    await t.tap(find.byKey(const ValueKey('pick-ph3')));
    await t.tap(find.byKey(const ValueKey('pick-ph2')));
    await t.pump();
    expect(find.text('Add 2 photos'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('pick-photos-done')));
    await t.pumpAndSettle();
    for (final id in ['ph1', 'ph2', 'ph3']) {
      expect(find.byKey(ValueKey('job-photo-$id')), findsOneWidget);
    }

    // Take one off: it stays in the car's photos.
    await t.tap(
      find.descendant(
        of: find.byKey(const ValueKey('job-photo-ph1')),
        matching: find.byIcon(Icons.close),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Take off'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('job-photo-ph1')), findsNothing);

    await t.tap(find.text('Save'));
    await t.runAsync(() async {
      for (var k = 0; k < 20 && st.jobsOf('p').single.photos.length != 2; k++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await settleDown();
    });
    expect(st.jobsOf('p').single.photos, ['ph3', 'ph2']);
    expect(st.photosOf('p').length, 3);
  });

  testWidgets('photo details: linked to a part and to Work done, both kept', (
    t,
  ) async {
    t.view.physicalSize = const Size(2400, 3600);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    late Store st;
    await t.runAsync(() async {
      final (db, s) = await garage();
      st = s;
      await carDoc(db, 'p').collection('photos').doc('ph1').set({
        'url': 'https://x/ph1.jpg',
        'role': 'After',
        'tarih': '2026-10-07',
        'items': ['fogL'],
      });
      final jobs = carDoc(db, 'p').collection('jobs');
      await jobs.doc('cal').set({
        'tarih': '2026-10-07',
        'title': 'Brake calipers refinished',
        'type': 'restoration',
        'photos': ['ph1'],
      });
      await jobs.doc('fog').set({
        'tarih': '2026-11-01',
        'title': 'Fog lights fitted',
        'type': 'restoration',
      });
      await settleDown();
    });
    final p = st.photosOf('p').single;
    await t.pumpWidget(
      StoreScope(
        store: st,
        child: MaterialApp(
          home: PhotoPage(car: st.car('p')!, photo: p),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('WORK DONE (1)'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.byKey(const ValueKey('photo-job-cal'), skipOffstage: false),
      findsOneWidget,
    );

    // Link the fog light job; the calipers one is not offered again.
    await t.scrollUntilVisible(
      find.byKey(const ValueKey('photo-job-cal')),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('photo-link-job')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('pick-job-cal')), findsNothing);
    await t.tap(find.byKey(const ValueKey('pick-job-fog')));
    await t.pumpAndSettle();
    expect(find.text('WORK DONE (2)', skipOffstage: false), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('photo-page-save')));
    await t.runAsync(() async {
      for (var k = 0; k < 20; k++) {
        final fog = st.jobsOf('p').where((j) => j.id == 'fog').single;
        if (fog.photos.isNotEmpty) break;
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await settleDown();
    });
    Job job(String id) => st.jobsOf('p').singleWhere((j) => j.id == id);
    expect(job('cal').photos, ['ph1']);
    expect(job('fog').photos, ['ph1']);
    // The part link is untouched: the photo shows a part and two works.
    expect(st.photosOf('p').single.items, ['fogL']);
  });

  testWidgets('photo details Save keeps a taken date read meanwhile', (
    t,
  ) async {
    // Owner UAT 2026-12-11: the date showed only after a few uploads.
    // Replace with original read the date while the page was open, and
    // Save then wrote the page's old empty date back.
    t.view.physicalSize = const Size(2400, 3600);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    late Store st;
    late DocumentReference<Map<String, dynamic>> doc;
    await t.runAsync(() async {
      final (db, s) = await garage();
      st = s;
      doc = carDoc(db, 'p').collection('photos').doc('ph1');
      await doc.set({
        'url': 'https://x/ph1.jpg',
        'role': 'Condition',
        'tarih': '2026-12-11',
      });
      await settleDown();
    });
    await t.pumpWidget(
      StoreScope(
        store: st,
        child: MaterialApp(
          home: PhotoPage(car: st.car('p')!, photo: st.photosOf('p').single),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Uploaded 11.12.2026'), findsWidgets);
    // What Replace with original does when the new file has a date.
    await t.runAsync(() async {
      st.updatePhoto('p', 'ph1', {'taken': '2026-10-07'});
      await settleDown();
    });
    await t.pumpAndSettle();
    expect(find.text('Taken 07.10.2026'), findsWidgets);
    await t.tap(find.byKey(const ValueKey('photo-page-save')));
    await t.runAsync(settleDown);
    expect(st.photosOf('p').single.taken, '2026-10-07');
  });

  testWidgets('When was it taken? offers reading the date from the file', (
    t,
  ) async {
    String? got = 'none';
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () async => got = await pickHistDate(
              c,
              '',
              title: 'When was it taken?',
              auto: ('Read from the photo file', () async => '2026-10-07'),
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    expect(find.text('Read from the photo file'), findsOneWidget);
    await t.tap(find.text('Read from the photo file'));
    await t.pumpAndSettle();
    expect(got, '2026-10-07');
  });
}
