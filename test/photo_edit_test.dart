// Crop and rotate, and swiping through photos full screen (owner
// 2026-12-10).

import 'package:carprojects/models.dart';
import 'package:carprojects/photo_edit.dart';
import 'package:carprojects/photo_editor.dart';
import 'package:carprojects/photo_meta.dart';
import 'package:carprojects/photo_viewer.dart';
import 'package:carprojects/screens/car_photos.dart';
import 'package:carprojects/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

class _Db implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// A 30 x 20 picture: red top left corner block, blue elsewhere. PNG, so
/// colours come back exactly.
Uint8List _pic() {
  final im = img.Image(width: 30, height: 20);
  img.fill(im, color: img.ColorRgb8(0, 0, 255));
  img.fillRect(im, x1: 0, y1: 0, x2: 9, y2: 9, color: img.ColorRgb8(255, 0, 0));
  return Uint8List.fromList(img.encodePng(im));
}

bool _red(img.Image o, int x, int y) {
  final p = o.getPixel(x, y);
  return p.r > 200 && p.b < 60;
}

/// Animations run out; the network pictures never load in tests, so their
/// spinners keep pumpAndSettle from ever settling.
Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  group('applying an edit', () {
    test('a right turn puts the top left corner top right', () {
      final o = img.decodeJpg(
        applyPhotoEdit(_pic(), const PhotoEdit(turns: 1)),
      )!;
      expect((o.width, o.height), (20, 30));
      expect(_red(o, 18, 1), isTrue);
      expect(_red(o, 1, 1), isFalse);
    });

    test('a left turn puts it bottom left', () {
      final o = img.decodeJpg(
        applyPhotoEdit(_pic(), const PhotoEdit(turns: 3)),
      )!;
      expect((o.width, o.height), (20, 30));
      expect(_red(o, 1, 28), isTrue);
      expect(_red(o, 18, 1), isFalse);
    });

    test('mirror puts it top right, same size', () {
      final o = img.decodeJpg(
        applyPhotoEdit(_pic(), const PhotoEdit(flip: true)),
      )!;
      expect((o.width, o.height), (30, 20));
      expect(_red(o, 28, 1), isTrue);
      expect(_red(o, 1, 1), isFalse);
    });

    test('crop keeps the box asked for', () {
      final o = img.decodeJpg(
        applyPhotoEdit(
          _pic(),
          const PhotoEdit(left: 0, top: 0, width: .5, height: .5),
        ),
      )!;
      expect((o.width, o.height), (15, 10));
      expect(_red(o, 2, 2), isTrue);
      // The right half only: no red in it.
      final r = img.decodeJpg(
        applyPhotoEdit(_pic(), const PhotoEdit(left: .5, width: .5)),
      )!;
      expect((r.width, r.height), (15, 20));
      expect(_red(r, 1, 1), isFalse);
    });

    test('the box turns with the picture', () {
      // Crop then turn = turn, then crop the turned box.
      const b = (0.0, 0.0, 0.5, 0.5);
      final (l, t, w, h) = turnBox(b.$1, b.$2, b.$3, b.$4);
      final o = img.decodeJpg(
        applyPhotoEdit(
          _pic(),
          PhotoEdit(turns: 1, left: l, top: t, width: w, height: h),
        ),
      )!;
      expect((o.width, o.height), (10, 15));
      expect(_red(o, 8, 1), isTrue); // red corner now top right
      // Four turns of the box: back where it was.
      var x = (0.1, 0.2, 0.3, 0.4);
      for (var i = 0; i < 4; i++) {
        x = turnBox(x.$1, x.$2, x.$3, x.$4);
      }
      expect(x.$1, closeTo(.1, 1e-9));
      expect(x.$2, closeTo(.2, 1e-9));
      expect(x.$3, closeTo(.3, 1e-9));
      expect(x.$4, closeTo(.4, 1e-9));
      final f = flipBox(.1, .2, .3, .4);
      expect(f.$1, closeTo(.6, 1e-9));
      expect((f.$2, f.$3, f.$4), (.2, .3, .4));
    });

    test('the capture date survives an edit', () {
      final im = img.Image(width: 40, height: 20);
      im.exif.exifIfd['DateTimeOriginal'] = '2019:05:21 12:06:30';
      final jpg = Uint8List.fromList(img.encodeJpg(im));
      final out = applyPhotoEdit(jpg, const PhotoEdit(turns: 1, width: .5));
      expect(captureDate(out), '2019-05-21');
    });

    test('a phone picture stored on its side is turned upright first', () {
      // Stored 30 x 20 with EXIF "turn right to view" (6): shown 20 x 30.
      final im = img.Image(width: 30, height: 20);
      im.exif.imageIfd.orientation = 6;
      final jpg = Uint8List.fromList(img.encodeJpg(im));
      final o = img.decodeJpg(
        applyPhotoEdit(
          jpg,
          const PhotoEdit(height: .5),
          shownW: 20,
          shownH: 30,
        ),
      )!;
      expect((o.width, o.height), (20, 15));
      // Orientation reset: the pixels are upright now.
      expect(o.exif.imageIfd.orientation ?? 1, 1);
    });

    test('nothing asked: no change', () {
      expect(const PhotoEdit().isNone, isTrue);
      expect(const PhotoEdit(turns: 4).isNone, isTrue);
      expect(const PhotoEdit(flip: true).isNone, isFalse);
      expect(const PhotoEdit(width: .9).isNone, isFalse);
    });
  });

  group('editor screen', () {
    Future<Uint8List?> open(WidgetTester t, Future<void> Function() act) async {
      Uint8List? got;
      var done = false;
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () async {
                got = await editPhoto(c, _pic());
                done = true;
              },
              child: const Text('go'),
            ),
          ),
        ),
      );
      await t.tap(find.text('go'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      // Let the picture decode so the editor knows its size.
      for (
        var i = 0;
        i < 20 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
        i++
      ) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump();
      }
      expect(find.text('Crop and rotate'), findsOneWidget);
      await act();
      await _settle(t);
      expect(done, isTrue);
      return got;
    }

    testWidgets('Done with no change gives back the same picture', (t) async {
      final pic = _pic();
      final got = await open(t, () async {
        await t.tap(find.byKey(const ValueKey('photo-edit-done')));
      });
      expect(got, pic);
    });

    testWidgets('turn right, Done: the picture comes back turned', (t) async {
      Uint8List? got;
      await t.runAsync(() async {});
      got = await open(t, () async {
        await t.tap(find.text('Right'));
        await t.pump();
        expect(find.text('Reset'), findsOneWidget);
        await t.runAsync(() async {
          await t.tap(find.byKey(const ValueKey('photo-edit-done')));
          await t.pump();
          for (var i = 0; i < 50; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
            await t.pump();
            if (find.text('Crop and rotate').evaluate().isEmpty) break;
          }
        });
      });
      final o = img.decodeJpg(got!)!;
      expect((o.width, o.height), (20, 30));
    });

    testWidgets('back out: nothing comes back', (t) async {
      final got = await open(t, () async {
        await t.tap(find.byType(CloseButton));
      });
      expect(got, isNull);
    });
  });

  group('swiping through photos', () {
    final photos = [
      for (var i = 1; i <= 3; i++)
        ViewerPhoto('https://x/p$i.jpg', 'Photo $i', subtitle: 'Taken 2025'),
    ];

    Future<void> show(
      WidgetTester t, {
      double width = 400,
      int index = 0,
    }) async {
      t.view.physicalSize = Size(width, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: PhotoViewerPage(photos: (_) => photos, index: index),
        ),
      );
      await t.pump();
    }

    testWidgets('swipe left and right on the phone', (t) async {
      await show(t);
      expect(find.text('Photo 1'), findsOneWidget);
      expect(find.textContaining('1 of 3'), findsOneWidget);
      // No arrow buttons on a phone: swiping is the way.
      expect(find.byKey(const ValueKey('photo-next')), findsNothing);
      await t.fling(find.byType(PageView), const Offset(-300, 0), 1000);
      await _settle(t);
      expect(find.text('Photo 2'), findsOneWidget);
      expect(find.textContaining('2 of 3'), findsOneWidget);
      await t.fling(find.byType(PageView), const Offset(300, 0), 1000);
      await _settle(t);
      expect(find.text('Photo 1'), findsOneWidget);
    });

    testWidgets('arrows and arrow keys on a computer', (t) async {
      await show(t, width: 1200);
      expect(find.byKey(const ValueKey('photo-prev')), findsNothing);
      await t.tap(find.byKey(const ValueKey('photo-next')));
      await _settle(t);
      expect(find.textContaining('2 of 3'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await _settle(t);
      expect(find.textContaining('3 of 3'), findsOneWidget);
      // Last one: no next arrow, and the key does nothing.
      expect(find.byKey(const ValueKey('photo-next')), findsNothing);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await _settle(t);
      expect(find.textContaining('3 of 3'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await _settle(t);
      expect(find.textContaining('2 of 3'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('photo-prev')));
      await _settle(t);
      expect(find.textContaining('1 of 3'), findsOneWidget);
    });

    testWidgets('opens at the photo tapped', (t) async {
      await show(t, index: 2);
      expect(find.text('Photo 3'), findsOneWidget);
      expect(find.textContaining('3 of 3'), findsOneWidget);
    });

    testWidgets('one photo: no count, no arrows', (t) async {
      t.view.physicalSize = const Size(1200, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(home: PhotoViewerPage(photos: (_) => [photos.first])),
      );
      expect(find.textContaining('of'), findsNothing);
      expect(find.byKey(const ValueKey('photo-next')), findsNothing);
    });
  });

  group('car photos', () {
    test('an edited photo remembers its first picture', () {
      final p = CarPhoto('p', {
        'url': 'https://x/new.jpg',
        'thumb': 'https://x/new_t.jpg',
        'orig': 'https://x/old.jpg',
        'origThumb': 'https://x/old_t.jpg',
        'tarih': '2026-12-10',
      });
      expect(p.edited, isTrue);
      expect(p.orig, 'https://x/old.jpg');
      expect(CarPhoto('q', {'url': 'u'}).edited, isFalse);
    });

    testWidgets('the car viewer follows the store and offers crop', (t) async {
      final st = Store('u', db: _Db());
      st.carsLoaded = true;
      st.cars = [
        Car('c', {'name': 'Mustang', 'make': 'Ford'}),
      ];
      st.photos['c'] = [
        CarPhoto('a', {
          'url': 'https://x/a.jpg',
          'caption': 'Front',
          'tarih': '2026-12-01',
          'items': ['part1'],
        }),
        CarPhoto('b', {
          'url': 'https://x/b.jpg',
          'caption': 'Rear',
          'tarih': '2026-12-02',
          'orig': 'https://x/b0.jpg',
        }),
      ];
      st.jobs['c'] = [
        Job('j', {
          'title': 'Paint',
          'photos': ['a'],
        }),
      ];
      await t.pumpWidget(
        StoreScope(
          store: st,
          child: MaterialApp(
            home: Builder(
              builder: (c) => TextButton(
                onPressed: () =>
                    openCarPhotos(c, st.cars.first, st.photosOf('c')),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('go'));
      await _settle(t);
      expect(find.text('Front'), findsOneWidget);
      expect(find.byKey(const ValueKey('photo-crop')), findsOneWidget);
      // v0.29.6: no three-dots menu; Delete is right there, Undo only
      // when the photo was cropped or turned.
      expect(find.byType(PopupMenuButton<String>), findsNothing);
      expect(find.byKey(const ValueKey('photo-delete')), findsOneWidget);
      expect(find.byKey(const ValueKey('photo-undo')), findsNothing);
      // Delete asks first and says what the photo is linked to.
      await t.tap(find.byKey(const ValueKey('photo-delete')));
      await _settle(t);
      expect(find.text('Delete this photo?'), findsOneWidget);
      expect(find.textContaining('1 part and 1 Work done job'), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await _settle(t);
      expect(find.text('Front'), findsOneWidget);
      await t.fling(find.byType(PageView), const Offset(-300, 0), 1000);
      await _settle(t);
      expect(find.text('Rear'), findsOneWidget);
      // Edited before: undo is offered too.
      expect(find.byKey(const ValueKey('photo-undo')), findsOneWidget);
    });
  });
}
