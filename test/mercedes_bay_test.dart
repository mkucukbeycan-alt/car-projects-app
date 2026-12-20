// The Mercedes E 200 d (P03) stands in its bay as a cut-out of Mehmet's
// own picture (owner 2026-12-20), like the 997: on the shared floor, with
// the drawn lines, tyre shadows and live bay number.
// With SHOTS=1 this also writes screenshots
// (SHOTS=1 flutter test --update-goldens test/mercedes_bay_test.dart).
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/rendering.dart' show RenderImage;
import 'package:carprojects/bay_picture.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/net_photo.dart';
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

Store _store({String mustangBay = ''}) {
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
      'bay': mustangBay,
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
  String mustangBay = '',
}) async {
  if (shots) await t.runAsync(loadFonts);
  t.view.physicalSize = size * 3;
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    StoreScope(
      store: _store(mustangBay: mustangBay),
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
  test('the E 200 d gets its cut-out', () {
    for (final m in ['E 200 d', 'E200d', 'E 200d', 'E-Class E 200 d']) {
      expect(bayOf(_merc(m)), ('asset', 'mercedes_e200d'), reason: m);
    }
    expect(bayFits['mercedes_e200d'], isNotNull);
    // Other Mercedes do not get it.
    expect(bayOf(_merc('C 180')).$1, 'body');
  });

  Future<void> checkBay(WidgetTester t) async {
    final pic = find.byWidgetPredicate(
      (w) =>
          w is Image &&
          w.image is AssetImage &&
          (w.image as AssetImage).assetName ==
              'assets/garage/mercedes_e200d.png',
    );
    expect(pic, findsOneWidget);
    final s = t.getSize(pic);
    expect(s.width / s.height, closeTo(1200 / 377, .01));
    // Drawn to scale: the 997 is 4,435 mm, the E-Class 4,923 mm.
    final porsche = find.byWidgetPredicate(
      (w) =>
          w is Image &&
          w.image is AssetImage &&
          (w.image as AssetImage).assetName == 'assets/garage/porsche_997.png',
    );
    if (porsche.evaluate().isNotEmpty) {
      expect(t.getSize(porsche).width / s.width, closeTo(4435 / 4923, .005));
    }
    expect(find.text('P03'), findsOneWidget);
  }

  testWidgets('garage on a phone', (t) async {
    await _garage(t, const Size(412, 900), '1-phone', scroll: 760);
    await checkBay(t);
  });

  testWidgets('garage on a desktop', (t) async {
    await _garage(t, const Size(1280, 900), '2-desktop', scroll: 300);
    await checkBay(t);
  });

  testWidgets('an uploaded Mustang picture is drawn to scale too', (t) async {
    // Mehmet's Mustang has its own uploaded side view.
    NetPhoto.debugBuilder = (url, fit) => Image.asset(
      'assets/garage/mustang_ii.png',
      key: const ValueKey('uploaded'),
      fit: fit,
    );
    addTearDown(() => NetPhoto.debugBuilder = null);
    await _garage(
      t,
      const Size(1280, 900),
      '3-uploaded-mustang',
      scroll: 300,
      mustangBay: 'https://example.com/mustang.png',
    );
    // The drawn picture of the car, after scaling.
    double carWidth(Finder f) {
      final raw = find.descendant(
        of: f,
        matching: find.byType(RawImage),
        matchRoot: true,
      );
      final r = t.getRect(raw);
      final box = t.renderObject<RenderImage>(raw);
      final img = box.image!;
      final contain = math.min(r.width / img.width, r.height / img.height);
      return img.width * contain;
    }

    final mustang = carWidth(find.byKey(const ValueKey('uploaded')));
    final merc = carWidth(
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is AssetImage &&
            (w.image as AssetImage).assetName ==
                'assets/garage/mercedes_e200d.png',
      ),
    );
    expect(mustang / merc, closeTo(4445 / 4923, .02));
  });
}
