import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:carprojects/bay_picture.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/screens/search.dart';
import 'package:carprojects/screens/build_sheet.dart';
import 'package:carprojects/screens/car_page.dart';
import 'package:carprojects/screens/cars.dart';
import 'package:carprojects/screens/photos_tab.dart';
import 'package:carprojects/screens/spec.dart';
import 'package:carprojects/store.dart';
import 'package:carprojects/widgets.dart';
import 'package:carprojects/screens/notebook.dart' show WishTab;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Db implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Store _store() {
  final st = Store('u', db: _Db());
  st.carsLoaded = true;
  st.cars = [
    Car('c1', {
      'name': 'Porsche 997.1 Carrera 4S Cabrio',
      'make': 'Porsche',
      'model': '997 C4S Cabriolet',
      'year': 2007,
      'color': 'BRC metallic',
      'km': 95000,
      'currency': 'EUR',
      'spec': [
        {'key': 'Drive', 'factory': '4WD', 'now': 'RWD', 'tarih': '2025-03-01'},
        {'key': 'Body', 'factory': 'Cabriolet'},
      ],
    }),
    Car('c2', {
      'name': "74' Mustang II",
      'make': 'Ford',
      'year': 1974,
      'color': 'Black',
    }),
  ];
  st.build['c1'] = [
    BuildItem('b1', {
      'name': 'Steering wheel',
      'maker': 'Aftermarket',
      'tags': ['Upgrade'],
      'confidence': 'Confirmed',
    }),
    BuildItem('b2', {
      'name': 'Side markers',
      'unit': 'Body',
      'place': 'Spare',
      'origin': 'Original',
    }),
    BuildItem('b3', {'name': 'Engine mounts', 'number': '997.375.049.06'}),
  ];
  st.photos['c1'] = [
    CarPhoto('p1', {
      'url': '',
      'role': 'Before',
      'tarih': '2026-05-01',
      'items': ['b3'],
    }),
    CarPhoto('p2', {
      'url': '',
      'role': 'After',
      'tarih': '2026-11-01',
      'system': 'Body & paint',
    }),
  ];
  st.wish['c1'] = [
    WishItem('w1', {'title': 'AOS', 'status': 'Done'}),
    WishItem('w2', {'title': 'Battery drain', 'must': true}),
  ];
  return st;
}

Future<void> _show(WidgetTester t, Store st, Widget page) async {
  await t.binding.setSurfaceSize(const Size(420, 900));
  await t.pumpWidget(
    StoreScope(
      store: st,
      child: MaterialApp(home: page),
    ),
  );
  await t.pump();
}

void main() {
  testWidgets('garage home shows bays and shelves', (t) async {
    final st = _store();
    await _show(t, st, const CarsPage());
    expect(t.takeException(), isNull);
    expect(find.text('Porsche 997.1 Carrera 4S Cabrio'), findsOneWidget);
    expect(find.text('2007 · 997 C4S Cabriolet'), findsOneWidget);
    expect(find.text('RWD (from 4WD)'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('P01'), findsOneWidget);
    expect(find.text('P03'), findsOneWidget);
    expect(find.text('Park a car'), findsOneWidget);
    expect(find.text('Library'), findsOneWidget);
    expect(find.text('Job board'), findsOneWidget);
    expect(find.text('1 open'), findsOneWidget); // the open wish
    expect(find.text('2 vehicles · 1 open task'), findsOneWidget);
  });

  test('bay pictures: cut-outs, painted body styles, own picture', () {
    final st = _store();
    expect(bayOf(st.cars[0]), ('asset', 'porsche_997'));
    expect(bayOf(st.cars[1]), ('asset', 'mustang_ii'));
    // The black Mustang cut-out can't be repainted: red gives the classic.
    final red = Car('m', {
      'name': 'Mustang II',
      'year': 1974,
      'paint': 0xFFD0262B,
    });
    expect(bayOf(red), ('body', 'classic'));
    // The Porsche cut-out can.
    final p = Car('p', {'make': 'Porsche', 'model': '997', 'paint': 1});
    expect(bayOf(p), ('asset', 'porsche_997'));
    expect(bayOf(Car('x', {'make': 'Fiat', 'model': '124 Spider'})), (
      'body',
      'cabriolet',
    ));
    expect(bayOf(Car('x', {'make': 'VW', 'model': 'Golf', 'year': 2010})), (
      'body',
      'hatchback',
    ));
    expect(bayOf(Car('x', {'bay': 'body:truck'})), ('body', 'truck'));
    expect(bayOf(Car('x', {'bay': 'https://x/y.png'})), (
      'url',
      'https://x/y.png',
    ));
  });

  test('search words must all match, in any field', () {
    expect(matchesQuery('', ['x']), isTrue);
    expect(
      matchesQuery('engine 049', ['Engine mounts', '997.375.049.06']),
      isTrue,
    );
    expect(
      matchesQuery('engine 050', ['Engine mounts', '997.375.049.06']),
      isFalse,
    );
  });

  testWidgets('list tabs filter as you type', (t) async {
    final st = _store();
    await _show(t, st, Scaffold(body: WishTab(car: st.cars.first)));
    expect(find.text('Battery drain'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'aos');
    await t.pumpAndSettle();
    expect(find.text('Battery drain'), findsNothing);
    expect(find.text('AOS'), findsOneWidget);
    await t.tap(find.text('Must do').last);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('search finds part numbers', (t) async {
    final st = _store();
    expect(searchGarage(st, '375.049').single.title, 'Engine mounts');
    expect(searchGarage(st, 'mustang').single.kind, 'Cars');
    // Filters: one car, one type, and browsing with no words.
    expect(searchGarage(st, 'mounts', car: 'c2'), isEmpty);
    expect(searchGarage(st, '', car: 'c1', kind: 'Parts').length, 3);
    expect(searchGarage(st, '', kind: 'Photos').length, 2);
    expect(searchGarage(st, ''), isEmpty);
    await _show(t, st, const SearchPage());
    await t.enterText(find.byType(TextField), 'markers');
    await t.pumpAndSettle();
    expect(find.text('Side markers'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('painted body style draws', (t) async {
    await _show(
      t,
      _store(),
      Scaffold(
        body: SizedBox(
          width: 300,
          height: 100,
          child: BayPicture(
            Car('x', {
              'make': 'Fiat',
              'model': '124 Spider',
              'paint': 0xFFD0262B,
            }),
          ),
        ),
      ),
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('every car tab opens', (t) async {
    final st = _store();
    await _show(t, st, const CarPage(carId: 'c1'));
    expect(t.takeException(), isNull);
    expect(find.textContaining('50% · 1 of 2'), findsOneWidget);
    expect(find.text('SPEC · 1 CHANGED'), findsOneWidget);
    for (final tab in ['Parts (3)', 'Photos (2)', 'Log', 'Money']) {
      await t.tap(find.text(tab));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: tab);
    }
    // Log sub-views.
    await t.tap(find.text('Log'));
    await t.pumpAndSettle();
    for (final s in ['Notebook (0)', 'Jobs (0)', 'Maintenance (0)']) {
      await t.tap(find.text(s));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: s);
    }
  });

  testWidgets('parts tab groups by system and finds by number', (t) async {
    final st = _store();
    await _show(t, st, Scaffold(body: BuildTab(car: st.cars.first)));
    expect(find.text('Interior'), findsWidgets); // steering wheel
    expect(find.text('Engine'), findsWidgets);
    await t.enterText(find.byType(TextField).first, '375.049');
    await t.pumpAndSettle();
    expect(find.text('Engine mounts'), findsOneWidget);
    expect(find.text('Steering wheel'), findsNothing);
  });

  testWidgets('part editor, photo page and photos tab open', (t) async {
    final st = _store();
    final car = st.cars.first;
    for (final page in <Widget>[
      BuildItemPage(car: car, item: st.buildOf('c1').first),
      BuildItemPage(car: car, preset: {'name': 'Side markers', 'unit': 'Body'}),
      PhotoPage(car: car, photo: st.photosOf('c1').first),
      SpecEditor(car: car),
      SpecEditor(car: st.cars[1]),
      Scaffold(body: PhotosTab(car: car)),
    ]) {
      await _show(t, st, page);
      expect(t.takeException(), isNull, reason: '${page.runtimeType}');
    }
  });
}
