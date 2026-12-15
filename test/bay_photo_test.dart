// The garage home with the 997 cut out of Mehmet's own picture of his car
// (2026-12-15): dark green, top up, no crest on the door.
// With SHOTS=1 this also writes screenshots
// (SHOTS=1 flutter test --update-goldens test/bay_photo_test.dart).
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:carprojects/bay_picture.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/screens/cars.dart';
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'parts_first_test.dart' show shots, loadFonts;

class _Db implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Store _store({int? paint}) {
  final st = Store('u', db: _Db());
  st.carsLoaded = true;
  st.cars = [
    Car('p', {
      'name': 'Porsche 997.1 C4S Cabriolet',
      'make': 'Porsche',
      'model': '997.1 C4S Cabriolet',
      'year': 2007,
      'color': 'BRC metallic',
      'km': 95000,
      'paint': ?paint,
    }),
    Car('m', {
      'name': "74' Mustang II",
      'make': 'Ford',
      'model': 'Mustang II Ghia',
      'year': 1974,
      'color': 'Black',
    }),
  ];
  return st;
}

Future<void> _garage(WidgetTester t, Store st, Size size, String name) async {
  if (shots) await t.runAsync(loadFonts);
  t.view.physicalSize = size * 3;
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    StoreScope(
      store: st,
      child: MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
        home: const CarsPage(),
      ),
    ),
  );
  // Bundled pictures load off the test clock.
  await t.runAsync(() async {
    for (final e in t.elementList(find.byType(Image))) {
      final img = e.widget as Image;
      await precacheImage(img.image, e);
    }
  });
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
  if (shots) {
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/bay_photo/$name.png'),
    );
  }
}

void main() {
  test('the 997 still uses its bundled cut-out and can be repainted', () {
    final st = _store(paint: 0xFF8E1B1B);
    expect(bayOf(st.cars[0]), ('asset', 'porsche_997'));
    expect(bayOf(st.cars[1]), ('asset', 'mustang_ii'));
  });

  testWidgets('garage on a phone', (t) async {
    await _garage(t, _store(), const Size(412, 900), '1-garage-phone');
  });

  testWidgets('garage on a desktop', (t) async {
    await _garage(t, _store(), const Size(1280, 800), '2-garage-desktop');
  });

  testWidgets('997 repainted (paint layer)', (t) async {
    await _garage(
      t,
      _store(paint: 0xFF8E1B1B),
      const Size(412, 600),
      '3-repainted-red',
    );
  });
}
