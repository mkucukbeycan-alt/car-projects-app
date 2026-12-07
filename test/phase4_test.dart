// Phase 4: photo capture dates, per-part purposes, evidence references.
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/photo_meta.dart';
import 'package:carprojects/screens/build_sheet.dart';
import 'package:carprojects/screens/evidence.dart';
import 'package:carprojects/screens/showcase.dart';
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

class _Db implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  test('EXIF dates', () {
    expect(exifDate('2025:07:14 10:22:01'), '2025-07-14');
    expect(exifDate('0000:00:00 00:00:00'), '');
    expect(exifDate('2025:02:30 10:00:00'), '');
    expect(exifDate(''), '');
  });

  test('capture date is read from the picture, not the upload day', () {
    final im = img.Image(width: 8, height: 8);
    im.exif.exifIfd['DateTimeOriginal'] = '2019:05:21 12:06:30';
    final jpg = Uint8List.fromList(img.encodeJpg(im));
    expect(captureDate(jpg), '2019-05-21');
    final plain = Uint8List.fromList(
      img.encodeJpg(img.Image(width: 8, height: 8)),
    );
    expect(captureDate(plain), '');
    final png = Uint8List.fromList(
      img.encodePng(img.Image(width: 8, height: 8)),
    );
    expect(captureDate(png), '');
  });

  test('old photos read as before', () {
    final p = CarPhoto('p', {
      'url': 'u',
      'role': 'Progress', // old name
      'tarih': '2026-07-01',
      'items': ['b1'],
    });
    expect(p.role, 'During');
    expect(p.roleFor('b1'), 'During');
    expect(p.roles, isEmpty);
    expect(p.taken, '');
    expect(p.when, '2026-07-01');
    // Saving it again keeps everything.
    final d = photoData(p);
    expect(d['roles'], isEmpty);
    expect(d['taken'], '');
    expect(d['parts'], isEmpty);
  });

  test('one photo: After for the steering wheel, Before for the dash', () {
    final st = Store('u', db: _Db());
    st.carsLoaded = true;
    final car = Car('c', {'name': 'Porsche'});
    st.cars = [car];
    st.build['c'] = [
      BuildItem('wheel', {'name': 'Steering wheel', 'system': 'Interior'}),
      BuildItem('dash', {'name': 'Dashboard', 'system': 'Interior'}),
    ];
    st.photos['c'] = [
      CarPhoto('old', {
        'url': 'a',
        'role': 'Before',
        'tarih': '2026-12-07',
        'taken': '2024-05',
        'items': ['wheel'],
      }),
      // Uploaded and stored once, with a purpose per part.
      CarPhoto('interior', {
        'url': 'b',
        'role': 'After',
        'tarih': '2026-12-07',
        'taken': '2025-09-01',
        'items': ['wheel', 'dash'],
        'roles': {'dash': 'Before'},
      }),
      CarPhoto('new', {
        'url': 'c',
        'role': 'After',
        'tarih': '2026-12-07',
        'items': ['dash'],
      }),
    ];
    final i = st.photosOf('c')[1];
    expect(i.roleFor('wheel'), 'After');
    expect(i.roleFor('dash'), 'Before');
    final pairs = showcaseOf(st, car)['Interior']!;
    final wheel = pairs.firstWhere((x) => x.title == 'Steering wheel');
    final dash = pairs.firstWhere((x) => x.title == 'Dashboard');
    expect(wheel.before!.id, 'old');
    expect(wheel.after!.id, 'interior');
    expect(dash.before!.id, 'interior');
    expect(dash.after!.id, 'new');
  });

  test('uploads never default to Before', () {
    // The default purpose of addPhoto (see build_sheet.dart).
    expect(photoRoleOf(''), 'Condition');
    expect(CarPhoto('x', {}).role, isNot('Before'));
  });

  test('evidence references point at records that exist', () {
    final st = Store('u', db: _Db());
    st.cars = [Car('c', {})];
    st.docs['c'] = [
      CarDoc('d1', {
        'kind': 'Spec sheet',
        'title': 'Porsche CoA',
        'tarih': '2007',
      }),
    ];
    st.photos['c'] = [
      CarPhoto('p1', {
        'url': 'u',
        'caption': 'Option codes',
        'taken': '2025-03',
      }),
    ];
    expect(evidenceOf(st, 'c', 'doc:d1'), ('Document', 'Porsche CoA', '2007'));
    expect(evidenceOf(st, 'c', 'photo:p1'), (
      'Photo',
      'Option codes',
      '2025-03',
    ));
    expect(evidenceOf(st, 'c', 'doc:gone'), isNull);
    expect(evidenceOf(st, 'c', 'nonsense'), isNull);
  });
}
