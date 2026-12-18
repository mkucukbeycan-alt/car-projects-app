// Photos of a part, a folder and a Work done by date, newest or oldest
// first (owner 2026-12-18).
import 'package:carprojects/models.dart';
import 'package:carprojects/net_photo.dart';
import 'package:carprojects/screens/jobs.dart' show JobEditor;
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'stage3_test.dart' show carDoc, garage, settleDown;

CarPhoto _p(String id, String tarih, [String taken = '']) =>
    CarPhoto(id, {'url': 'https://x/$id.jpg', 'tarih': tarih, 'taken': taken});

void main() {
  test('by taken date, else upload date; both directions', () {
    final ps = [
      _p('a', '2026-10-07', '2025-05-01'),
      _p('b', '2026-10-01'),
      _p('c', '2026-10-09', '2024'),
      _p('d', '2026-10-05', '2025-05-01'),
    ];
    List<String> ids(List<CarPhoto> l) => [for (final p in l) p.id];
    expect(ids(sortPhotosByDate(ps)), ['b', 'a', 'd', 'c']);
    expect(ids(sortPhotosByDate(ps, oldestFirst: true)), ['c', 'd', 'a', 'b']);
  });

  testWidgets('Work done photos follow the order switch, kept for the garage', (
    t,
  ) async {
    t.view.physicalSize = const Size(1236, 3600);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    NetPhoto.debugBuilder = (url, fit) => Container(color: Colors.grey);
    addTearDown(() => NetPhoto.debugBuilder = null);
    late Store st;
    await t.runAsync(() async {
      final (db, s) = await garage();
      st = s;
      final ph = carDoc(db, 'p').collection('photos');
      for (final (id, d, tk) in [
        ('ph1', '2026-10-07', '2025-05-01'),
        ('ph2', '2026-10-01', ''),
        ('ph3', '2026-10-09', '2024-03-02'),
      ]) {
        await ph.doc(id).set({
          'url': 'https://x/$id.jpg',
          'role': 'During',
          'tarih': d,
          'taken': ?(tk.isEmpty ? null : tk),
        });
      }
      await carDoc(db, 'p').collection('jobs').doc('cal').set({
        'tarih': '2026-10-07',
        'title': 'Brake calipers refinished',
        'type': 'restoration',
        'photos': ['ph3', 'ph1', 'ph2'],
      });
      await settleDown();
    });
    await t.pumpWidget(
      StoreScope(
        store: st,
        child: MaterialApp(
          home: JobEditor(car: st.car('p')!, job: st.jobsOf('p').single),
        ),
      ),
    );
    await t.pumpAndSettle();
    List<String> order() {
      final xs = {
        for (final id in ['ph1', 'ph2', 'ph3'])
          id: t.getTopLeft(find.byKey(ValueKey('job-photo-$id'))).dx,
      };
      return xs.keys.toList()..sort((a, b) => xs[a]!.compareTo(xs[b]!));
    }

    expect(find.text('Newest first'), findsOneWidget);
    expect(order(), ['ph2', 'ph1', 'ph3']);
    await t.tap(find.byKey(const ValueKey('photo-order')));
    await t.pumpAndSettle();
    expect(find.text('Oldest first'), findsOneWidget);
    expect(order(), ['ph3', 'ph1', 'ph2']);
    expect(st.photosOldestFirst, isTrue);
    await t.runAsync(settleDown);
    expect(st.garageSettings['photosOldest'], isTrue);
    // Only the view changed: the stored list is as it was.
    expect(st.jobsOf('p').single.photos, ['ph3', 'ph1', 'ph2']);
  });
}
