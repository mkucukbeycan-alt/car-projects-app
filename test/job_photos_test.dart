// Photos under a Work done record (owner 2026-12-11).
import 'package:carprojects/models.dart';
import 'package:carprojects/screens/jobs.dart' show JobEditor;
import 'package:carprojects/store.dart';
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
}
