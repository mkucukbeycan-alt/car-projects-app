import 'package:cloud_firestore/cloud_firestore.dart' hide Sum;
import 'package:carprojects/bay_picture.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/screens/search.dart';
import 'package:carprojects/screens/build_sheet.dart';
import 'package:carprojects/screens/car_page.dart';
import 'package:carprojects/screens/dossier.dart';
import 'package:carprojects/screens/cars.dart';
import 'package:carprojects/screens/photos_tab.dart';
import 'package:carprojects/screens/spec.dart';
import 'package:carprojects/screens/docs.dart';
import 'package:carprojects/screens/library.dart';
import 'package:carprojects/format.dart';
import 'package:carprojects/updater.dart';
import 'package:carprojects/screens/part_record.dart';
import 'package:garage_money/garage_money.dart' show Sum;
import 'package:carprojects/screens/showcase.dart';
import 'package:carprojects/progress.dart';
import 'package:carprojects/systems.dart';
import 'package:carprojects/store.dart';
import 'package:carprojects/widgets.dart';
import 'package:carprojects/screens/notebook.dart' show WishTab;
import 'package:carprojects/screens/vehicle.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Db implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Store _store() {
  final st = Store('u', db: _Db());
  st.carsLoaded = true;
  // Written for the full app (Settings > Show everything on).
  st.garageSettings = const {'showAll': true};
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
      'system': 'Body & exterior',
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

/// A 412 × 900 phone (MediaQuery size, which picks phone or wide layout).
void _phone(WidgetTester t, {double h = 900}) {
  t.view.physicalSize = Size(1236, h * 3);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
}

void main() {
  testWidgets('garage home shows bays and shelves', (t) async {
    final st = _store();
    await _show(t, st, const CarsPage());
    expect(t.takeException(), isNull);
    expect(find.text('Porsche 997.1 Carrera 4S Cabrio'), findsOneWidget);
    expect(find.text('997 C4S Cabriolet · 2007'), findsOneWidget);
    expect(find.text('RWD'), findsOneWidget);
    expect(find.text('Modified'), findsOneWidget);
    await t.tap(find.text('Modified'));
    await t.pumpAndSettle();
    expect(find.text('4WD'), findsOneWidget); // factory shown
    await t.tap(find.text('Close'));
    await t.pumpAndSettle();
    expect(find.text('1 must do'), findsOneWidget); // no percentage (UAT)
    expect(find.textContaining('%'), findsNothing);
    expect(find.text('P01'), findsOneWidget);
    expect(find.text('P03'), findsOneWidget);
    expect(find.text('Park a car'), findsOneWidget);
    expect(find.text('Library'), findsOneWidget);
    // Redesign stage 1: no Job board on the garage, no counters.
    expect(find.text('Job board'), findsNothing);
    expect(find.textContaining('open task'), findsNothing);
    expect(find.textContaining(' spare'), findsNothing);
  });

  test('bay pictures: cut-outs, painted body styles, own picture', () {
    final st = _store();
    expect(bayOf(st.cars[0]), ('asset', 'porsche_997'));
    expect(bayOf(st.cars[1]), ('asset', 'mustang_ii'));
    // Photo cut-outs show the car as photographed, whatever paint is set
    // (owner 2026-12-15); paint only tints the drawn body styles.
    final red = Car('m', {
      'name': 'Mustang II',
      'year': 1974,
      'paint': 0xFFD0262B,
    });
    expect(bayOf(red), ('asset', 'mustang_ii'));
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

  testWidgets('vehicle home: identity, quick actions, relevant blocks only', (
    t,
  ) async {
    final st = _store();
    _phone(t, h: 2400);
    await _show(t, st, const DossierPage(carId: 'c1')); // old entry point
    expect(t.takeException(), isNull);
    expect(find.byType(VehiclePage), findsOneWidget);
    expect(find.text('RWD · Modified from 4WD'), findsOneWidget);
    for (final a in ['Photo', 'Work done', 'Note', 'Document']) {
      expect(find.text(a), findsWidgets, reason: a);
    }
    expect(find.byKey(const ValueKey('block-mustDo')), findsOneWidget);
    expect(find.text('Battery drain'), findsOneWidget);
    expect(find.byKey(const ValueKey('block-recent')), findsOneWidget);
    // Nothing to say: no block.
    for (final k in ['attention', 'maintenance', 'investigations', 'papers']) {
      expect(find.byKey(ValueKey('block-$k')), findsNothing, reason: k);
    }
    expect(find.textContaining('%'), findsNothing);
    final tl = timelineOf(st, st.cars.first);
    expect(tl.first.tarih, '2026-11-01'); // newest photo first
    await _show(t, st, const TimelinePage(carId: 'c1'));
    expect(find.text('NOVEMBER 2026'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('every vehicle section opens from the All sections sheet', (
    t,
  ) async {
    final st = _store();
    _phone(t);
    await _show(t, st, const VehiclePage(carId: 'c1'));
    expect(t.takeException(), isNull);
    // Global bar on the vehicle page.
    for (final l in ['Garage', 'Search', 'Add', 'Settings']) {
      expect(find.text(l), findsWidgets, reason: l);
    }
    // Both modes: Show everything on, then the simple skeleton.
    for (final all in [true, false]) {
      st.garageSettings = {'showAll': all};
      await t.pumpWidget(const SizedBox());
      await _show(t, st, const VehiclePage(carId: 'c1'));
      for (final s in sectionsFor(all)) {
        await t.tap(find.text('Sections'));
        await t.pumpAndSettle();
        for (final x in sectionsFor(all)) {
          expect(find.byKey(ValueKey('section-${x.name}')), findsOneWidget);
        }
        await t.tap(find.byKey(ValueKey('section-${s.name}')));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: s.label);
        expect(find.text(s.labelIn(all)), findsWidgets, reason: s.label);
      }
    }
    st.garageSettings = const {'showAll': true};
    // The old car page links land on the same places.
    await t.pumpWidget(const SizedBox());
    await _show(t, st, const CarPage(carId: 'c1', initialTab: 4));
    expect(find.text('Report'), findsOneWidget);
    expect(find.text('SPEC · 1 CHANGED'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await _show(
      t,
      st,
      const CarPage(carId: 'c1', initialTab: 3, initialLog: 2),
    );
    expect(find.text('Work done (0)'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Sections sits in the bottom bar and opens by sliding up', (
    t,
  ) async {
    // Owner 2026-12-17: All sections moves from the top to the bottom bar.
    final st = _store();
    _phone(t);
    await _show(t, st, const VehiclePage(carId: 'c1'));
    expect(find.text('All sections'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Sections'),
      ),
      findsOneWidget,
    );
    // Slide the bar up: the sheet opens.
    await t.fling(find.byType(NavigationBar), const Offset(0, -200), 1000);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('section-parts')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('section-parts')));
    await t.pumpAndSettle();
    expect(find.text('Parts'), findsWidgets);
    // The other bar buttons still do their own thing (Add = quick add).
    await t.tap(find.text('Add'));
    await t.pumpAndSettle();
    expect(find.textContaining('Adding to'), findsOneWidget);
    expect(t.takeException(), isNull);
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

  test('old systems and photo purposes read as the new ones', () {
    expect(systems.length, 8);
    expect(systemName('Brakes & wheels'), 'Chassis');
    expect(systemName('Body & paint'), 'Body & exterior');
    expect(systemName('Papers & general'), 'General');
    final p = CarPhoto('x', {
      'role': 'ID / number',
      'system': 'Suspension & steering',
      'also': ['Brakes & wheels', 'Engine'],
      'partNo': '997.375',
    });
    expect(p.role, 'Part number');
    expect(p.system, 'Chassis');
    expect(p.also, ['Engine']);
    expect(p.inSystem('Engine'), isTrue);
    expect(CarPhoto('y', {'role': 'Progress'}).role, 'During');
    final b = BuildItem('b', {'name': 'MSD coil', 'unit': 'Engine'});
    expect(b.subcomponent, 'Ignition');
  });

  test('progress by area is kept apart from documentation', () {
    final st = _store();
    final a = areaProgress(st.wishOf('c1'), const [], const [], st.money);
    expect(a['Mechanical']!.done, 1); // AOS
    expect(a['Electrical']!.total, 1); // battery drain
    final d = documentation(st.buildOf('c1'), st.photosOf('c1'));
    expect(d['Parts photographed']!.done, 1);
    expect(d['Part numbers recorded']!.done, 1);
    expect(d['Before & after']!.done, 0);
  });

  testWidgets('before & after pairs by area; presentation has no costs', (
    t,
  ) async {
    final st = _store();
    final areas = showcaseOf(st, st.cars.first);
    expect(areas.keys, containsAll(['Engine bay', 'Exterior']));
    // Only photos of the same part are paired; the rest stand alone.
    for (final pair in areas.values.expand((x) => x)) {
      if (pair.before != null && pair.after != null) {
        expect(
          pair.before!.items.toSet().intersection(pair.after!.items.toSet()),
          isNotEmpty,
        );
      }
    }
    await _show(t, st, const ShowcasePage(carId: 'c1', presentation: true));
    expect(find.text('ENGINE BAY'), findsOneWidget);
    expect(find.textContaining('€'), findsNothing);
    expect(find.text('Present'), findsNothing);
  });

  test('documents: newest paper of a kind decides what is due', () {
    final today = DateTime(2026, 12, 6);
    final docs = [
      CarDoc('a', {'kind': 'Insurance', 'due': '2026-01-10'}),
      CarDoc('b', {'kind': 'Insurance', 'due': '2026-12-20'}),
      CarDoc('c', {'kind': 'Inspection', 'due': '2026-12-01'}),
      CarDoc('d', {'kind': 'Registration'}),
      CarDoc('e', {'kind': 'Spec sheet', 'mime': 'application/pdf'}),
    ];
    final soon = dueSoon(docs, today);
    expect(soon.map((d) => d.id), ['c', 'b']);
    expect(docDueText(soon.first, today), 'Inspection ran out 5 days ago');
    expect(docDueText(soon.last, today), 'Insurance runs out in 14 days');
    expect(docs.last.isPdf, isTrue);
    expect(SpecSheet({'url': 'x', 'mime': 'application/pdf'}).isPdf, isTrue);
  });

  testWidgets('documents page lists papers and the due warning', (t) async {
    final st = _store();
    final due = DateTime.now().add(const Duration(days: 10));
    st.docs['c1'] = [
      CarDoc('a', {
        'kind': 'Insurance',
        'title': 'Kasko',
        'due':
            '${due.year}-${'${due.month}'.padLeft(2, '0')}-'
            '${'${due.day}'.padLeft(2, '0')}',
      }),
    ];
    await _show(t, st, const DocsPage(carId: 'c1'));
    expect(find.text('Kasko runs out in 10 days'), findsOneWidget);
    expect(find.text('VEHICLE PAPERS'), findsOneWidget);
  });

  testWidgets('library: manuals by kind, linked ones in the car documents', (
    t,
  ) async {
    final st = _store();
    st.library = [
      LibraryItem('l1', {
        'kind': 'Workshop manual',
        'title': '997 Workshop Manual',
        'link': 'example.com/997.pdf',
        'cars': ['c1'],
        'system': 'Engine',
      }),
      LibraryItem('l2', {'kind': 'Parts catalogue', 'title': 'Generic'}),
      LibraryItem('l3', {'kind': 'Nonsense'}),
    ];
    expect(st.library[2].kind, 'Other');
    expect(st.libraryOf('c1').map((l) => l.id), ['l1']);
    await _show(t, st, const LibraryPage());
    expect(find.text('WORKSHOP MANUAL'), findsOneWidget);
    expect(find.text('PARTS CATALOGUE'), findsOneWidget);
    expect(find.textContaining('Whole garage'), findsWidgets);
    await _show(t, st, const DocsPage(carId: 'c1'));
    expect(find.text('TECHNICAL'), findsOneWidget);
    expect(find.text('997 Workshop Manual'), findsOneWidget);
    expect(find.text('Generic'), findsNothing);
  });

  test('garage running costs can be shown in TRY', () {
    final s = Sum()..tl = 1500;
    expect(s.inCur('TL'), 1500);
    expect(cm(1500, 'TL'), '1,500 ₺');
  });

  test('updates: the newest APK release is found', () {
    final r = newestRelease([
      {'tag_name': 'build-logs', 'assets': []},
      {
        'tag_name': 'v0.9.0.44',
        'assets': [
          {'name': 'MKsGarage-0.9.0.44.apk', 'browser_download_url': 'a44'},
        ],
      },
      {
        'tag_name': 'v0.9.1.47',
        'assets': [
          {'name': 'MKsGarage-0.9.1.47.apk', 'browser_download_url': 'a47'},
        ],
      },
      {'tag_name': 'v0.9.2.50', 'draft': true, 'assets': []},
    ]);
    expect(r!.name, '0.9.1.47');
    expect(r.build, 47);
    expect(r.apk, 'a47');
  });

  test('part attributes are independent; tasks and progress kept apart', () {
    final b = BuildItem('x', {
      'name': 'Front strut',
      'maker': 'Aftermarket',
      'tags': ['Modified'],
      'confidence': 'Confirmed',
      'brand': 'Bilstein',
      'position': 'Front left',
    });
    expect(b.installStatus, 'Installed');
    expect(b.originality, 'Aftermarket · Modified');
    expect(b.confidence, 'Confirmed');
    expect(BuildItem('o', {'place': 'Ordered'}).installStatus, 'Ordered');
    expect(BuildItem('s', {'place': 'Spare'}).installStatus, 'Spare');
    final nf = BuildItem('n', {'place': 'Not fitted', 'fate': 'For sale'});
    expect(nf.installStatus, 'Not fitted');
    expect(nf.isOff, isFalse);
    expect(nf.fate, '');
    expect(nf.isPart, isFalse);
    final doc = documentation([b, nf], const []);
    expect(doc['Part numbers recorded']!.total, 1); // the absent one is no part
    expect(missingInfo(Car('c', {}), [nf], const [])['Parts not verified'], 1);
    expect(
      missingInfo(Car('c', {}), [nf], const [])['Parts without a number'],
      0,
    );
    expect(BuildItem('g', {'maker': 'Genuine'}).originality, 'OEM replacement');
    final notes = [
      NoteEntry('q', {
        'kind': 'Question',
        'status': 'Open',
        'title': 'Which oil?',
      }),
      NoteEntry('t', {
        'kind': 'Note',
        'status': 'Open',
        'task': true,
        'title': 'Fit seals',
      }),
    ];
    final wishes = [
      WishItem('w', {'title': 'AOS'}),
    ];
    expect(openWork(wishes, notes), 2); // the question is not work
    final car = Car('c', {});
    final st = _store();
    final p = restorationProgress(
      car,
      [
        WishItem('a', {'title': 'Paint', 'status': 'Done'}),
        ...wishes,
      ],
      const [],
      const [],
      st.money,
    );
    expect(progressText(p), '1 of 2 planned jobs completed — 50%');
    expect(
      progressText(
        restorationProgress(car, const [], const [], const [], st.money),
      ),
      'No planned work recorded',
    );
    expect(missingInfo(car, [b], notes)['Open questions'], 1);
  });

  testWidgets('component record shows the three attributes', (t) async {
    final st = _store();
    await _show(t, st, PartRecordPage(car: st.cars.first, itemId: 'b3'));
    expect(find.text('Engine mounts'), findsOneWidget);
    expect(find.text('997.375.049.06'), findsOneWidget);
    expect(find.text('Installed'), findsWidgets);
    expect(find.textContaining('Photo evidence'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
