// The Mercedes E 200 d (P03) stands in the garage as Mehmet's own finished
// bay picture (owner 2026-12-20): bundled like the 997, but shown whole,
// at its own 3:1 proportions, with its own lines and P03 badge, so the
// garage draws no lines, light, shadow or number over it.
// With SHOTS=1 this also writes screenshots
// (SHOTS=1 flutter test --update-goldens test/mercedes_bay_test.dart).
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

Car _merc([String model = 'E 200 d']) => Car('e', {
  'name': 'Mercedes-Benz $model',
  'make': 'Mercedes-Benz',
  'model': model,
  'year': 2017,
  'color': 'Obsidian black',
});

Store _store() {
  final st = Store('u', db: _Db());
  st.carsLoaded = true;
  st.cars = [
    Car('p', {
      'name': 'Porsche 997.1 C4S Cabriolet',
      'make': 'Porsche',
      'model': '997.1 C4S Cabriolet',
      'year': 2007,
      'color': 'BRC metallic',
    }),
    Car('m', {
      'name': "74' Mustang II",
      'make': 'Ford',
      'model': 'Mustang II Ghia',
      'year': 1974,
      'color': 'Red',
    }),
    _merc(),
  ];
  return st;
}

Future<void> _garage(
  WidgetTester t,
  Size size,
  String name, {
  double scroll = 0,
}) async {
  if (shots) await t.runAsync(loadFonts);
  t.view.physicalSize = size * 3;
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    StoreScope(
      store: _store(),
      child: MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
        home: const CarsPage(),
      ),
    ),
  );
  if (scroll > 0) {
    await t.drag(find.byType(ListView), Offset(0, -scroll));
    await t.pumpAndSettle();
  }
  await t.runAsync(() async {
    for (final e in t.elementList(find.byType(Image))) {
      await precacheImage((e.widget as Image).image, e);
    }
    final ctx = t.element(find.byType(GarageFloor));
    await precacheImage(AssetImage(garageTheme.floor), ctx);
  });
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
  if (shots) {
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/mercedes_bay/$name.png'),
    );
  }
}

void main() {
  test('the E 200 d gets its whole-bay picture', () {
    for (final m in ['E 200 d', 'E200d', 'E 200d', 'E-Class E 200 d']) {
      expect(bayOf(_merc(m)), ('asset', 'mercedes_e200d'), reason: m);
      expect(bayScene(_merc(m)), 'assets/garage/mercedes_e200d.png');
    }
    // The cut-outs stay cut-outs.
    final st = _store();
    expect(bayScene(st.cars[0]), isNull);
    expect(bayScene(st.cars[1]), isNull);
    // Other Mercedes do not get it.
    expect(bayScene(_merc('C 180')), isNull);
  });

  Future<void> checkScene(WidgetTester t) async {
    final pic = find.byWidgetPredicate(
      (w) =>
          w is Image &&
          w.image is AssetImage &&
          (w.image as AssetImage).assetName ==
              'assets/garage/mercedes_e200d.png',
    );
    expect(pic, findsOneWidget);
    final s = t.getSize(pic);
    // Its own proportions, not cropped or stretched.
    expect(s.width / s.height, closeTo(2172 / 724, .01));
    final img = t.widget<Image>(pic);
    expect(img.fit, BoxFit.contain);
    // The badge is in the picture: no drawn P03 on top of it.
    expect(find.text('P03'), findsNothing);
    expect(find.text('P01'), findsOneWidget);
    expect(find.text('P04'), findsOneWidget); // the empty bay
  }

  testWidgets('garage on a phone', (t) async {
    await _garage(t, const Size(412, 900), '1-phone', scroll: 760);
    await checkScene(t);
  });

  testWidgets('garage on a desktop', (t) async {
    await _garage(t, const Size(1280, 900), '2-desktop', scroll: 300);
    await checkScene(t);
  });
}
