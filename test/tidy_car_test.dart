// Tidy up this car (owner 2026-12-18, "1,2,3,5" after the knowledge-export
// review). The fixtures copy real cases from that export: the 997's AOS
// typed as 99710703800 while the genuine one in stock is 99710703801, the
// Mustang's MSD box and coil kept both as off-car lines and as parts in
// stock, side markers left and right, and wishlist items recorded twice.
import 'package:carprojects/ai_brief.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/readiness.dart' show needClaims;
import 'package:carprojects/screens/tidy_car_page.dart';
import 'package:carprojects/store.dart';
import 'package:carprojects/tidy_car.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'stage3_test.dart' show carDoc, col, settleDown;

BuildItem _line(String id, Map<String, dynamic> m) =>
    BuildItem(id, {'confidence': 'Confirmed', ...m});

Item _item(String id, String name, {String no = '', String car = 'm'}) =>
    Item(id, {
      'name': name,
      'state': 'In stock',
      if (no.isNotEmpty) 'partNo': no,
      'carId': car,
      'costCar': car,
    });

Car _car([Map<String, dynamic> m = const {}]) =>
    Car('m', {'name': 'Mustang', 'make': 'Ford', ...m});

void main() {
  group('numbers and words', () {
    test('part numbers in a text', () {
      expect(partNumbersIn('MSD Digital 6AL 6425, NGK TR5 2238, Varta F17'), [
        '6al',
        '6425',
        'tr5',
        '2238',
        'f17',
      ]);
      expect(partNumbersIn('99710703800; 99710713800'), [
        '99710703800',
        '99710713800',
      ]);
      expect(partNumbersIn('Steel mesh. Exact numbers unknown.'), isEmpty);
    });
    test('numbers that differ only at the end', () {
      expect(nearNumber('99710703800', '99710703801'), isTrue);
      expect(nearNumber('99710703800', '99710713800'), isFalse);
      expect(nearNumber('6425', '6426'), isFalse); // too short to tell
    });
    test('left and right', () {
      expect(sideOf('Side marker front LH'), 'L');
      expect(sideOf('Front Right Side Marker Bezel'), 'R');
      expect(sideOf('Side markers'), '');
    });
  });

  group('1. car facts for AI', () {
    final lines = [
      _line('vin', {
        'name': 'VIN',
        'note': 'Exact VIN not recovered',
        'kind': 'fact',
        'place': 'Fitted',
      }),
      _line('reg', {
        'name': 'Registration',
        'note': '1976 Ford Mustang II Ghia',
        'kind': 'fact',
        'place': 'Fitted',
      }),
      _line('v6', {'name': 'Engine', 'place': 'Fitted'}),
    ];
    test('offers fact lines not yet on the card', () {
      final f = factSuggestions(
        _car({'aiFacts': '- Registration: 1976 Ford Mustang II Ghia'}),
        lines,
      );
      expect(f.map((x) => x.text), ['VIN: Exact VIN not recovered']);
    });
    test('a dismissed fact is not offered again', () {
      expect(
        factSuggestions(
          _car({
            tidyDismissedField: ['fact:vin', 'fact:reg'],
          }),
          lines,
        ),
        isEmpty,
      );
    });
    test('appends one line each', () {
      expect(
        withFacts('Body 1974', ['VIN: not recovered']),
        'Body 1974\n- VIN: not recovered',
      );
      expect(withFacts('', ['A']), '- A');
    });
  });

  group('1b. facts about one unit (owner 2026-12-18)', () {
    final lines = [
      _line('v6', {
        'name': 'V6 Engine assembly',
        'unit': 'Engine — Current 2.8L Cologne V6',
        'place': 'Fitted',
        'system': 'Engine',
        'note': 'Rebuilt 2025',
      }),
      _line('v6pump', {
        'name': 'Ford V6 water pump',
        'unit': 'Engine — Current 2.8L Cologne V6',
        'place': 'Fitted',
        'system': 'Engine',
        'on': 'v6',
      }),
      _line('v8', {
        'name': 'V8 Engine assembly',
        'unit': 'Engine — Future 302 V8 conversion',
        'place': 'Off the car',
        'system': 'Engine',
      }),
      _line('top', {
        'name': 'Gearbox — Toploader Manual 3-spd',
        'number': 'RAN-BM',
        'place': 'Off the car',
        'system': 'Transmission',
      }),
      _line('rad', {
        'name': 'Gearbox — RAD (SR4) Manual 4-spd',
        'place': 'Fitted',
        'system': 'Transmission',
      }),
      _line('crank', {
        'name': 'Crankshaft balance',
        'number': '2MA',
        'note': 'Believed to require 28-oz external imbalance',
        'kind': 'fact',
        'place': 'Off the car',
        'on': 'v8',
      }),
      _line('marks', {
        'name': 'Engine markings',
        'number': '24 G / E / 4 74',
        'unit': 'Engine — Current 2.8L Cologne V6',
        'kind': 'fact',
        'place': 'Fitted',
        'system': 'Engine',
      }),
      _line('donor', {
        'name': 'Gearbox donor identification',
        'number': 'RAN-BM',
        'unit': 'Gearbox — Future V8 drivetrain',
        'kind': 'fact',
        'place': 'Off the car',
        'system': 'Transmission',
      }),
      _line('trans', {
        'name': 'Transmission identification',
        'number': '13-32-066-903',
        'unit': 'Gearbox — Current 4-speed manual',
        'kind': 'fact',
        'place': 'Fitted',
        'system': 'Transmission',
      }),
      _line('orig', {
        'name': 'Original factory drivetrain',
        'note': 'Believed to be 2.8L V6 with 4-speed manual',
        'unit': 'Vehicle identity and history',
        'kind': 'fact',
        'place': 'Off the car',
        'system': 'Driveline',
      }),
      _line('paint', {
        'name': 'Exterior paint',
        'note': 'Full repaint',
        'kind': 'fact',
        'place': 'Fitted',
      }),
    ];
    test('engines and gearboxes are units, their pumps are not', () {
      expect(unitLines(lines).map((u) => u.id), ['v6', 'v8', 'top', 'rad']);
    });
    test('each unit fact names its unit, or asks', () {
      final u = {
        for (final x in unitFactSuggestions(_car(), lines))
          x.fact.id: x.sure?.id ?? '?',
      };
      expect(u, {
        'crank': 'v8', // it sits on the V8
        'marks': 'v6', // same detail as the V6
        'donor': 'top', // same number as the Toploader
        'trans': '?', // an old gearbox name: the owner picks
      });
    });
    test('car-wide facts stay for Car facts for AI', () {
      expect(factSuggestions(_car(), lines).map((f) => f.line.id), [
        'orig',
        'paint',
      ]);
    });
    test('the note gains each fact once', () {
      final f = lines.firstWhere((l) => l.id == 'crank');
      expect(
        noteWithFacts('Rebuilt 2025', [f]),
        'Rebuilt 2025\nCrankshaft balance: 2MA · Believed to require 28-oz '
        'external imbalance',
      );
      expect(noteWithFacts(noteWithFacts('', [f]), [f]), factText(f));
    });
    test('the AI text tells a unit with its note', () {
      final text = aiBrief(
        car: _car(),
        data: BriefData(
          system: null,
          build: [
            ...lines.where((l) => l.id != 'crank'),
            _line('v8', {
              'name': 'V8 Engine assembly',
              'place': 'Off the car',
              'system': 'Engine',
              'note': 'Crankshaft balance: 2MA',
            }),
          ],
          items: const [],
          jobs: const [],
          wishes: const [],
          maint: const [],
          notes: const [],
        ),
        parts: const BriefParts(),
      );
      expect(
        text,
        contains('V8 Engine assembly · notes: Crankshaft balance: 2MA'),
      );
      expect(text, isNot(contains('Ford V6 water pump · notes')));
    });
  });

  group('2. same spare in two lists', () {
    final lines = [
      _line('box', {
        'name': 'Ignition control box',
        'number': '6425',
        'place': 'Off the car',
        'ord': 1,
      }),
      _line('mLH', {
        'name': 'Side marker front LH',
        'place': 'Off the car',
        'ord': 2,
      }),
      _line('fit', {
        'name': 'Ignition coil',
        'number': '8202',
        'place': 'Fitted',
        'ord': 3,
      }),
      _line('held', {
        'name': 'Starter relay',
        'place': 'Off the car',
        'items': ['relay'],
        'ord': 4,
      }),
    ];
    final items = [
      _item('msd', 'MSD 6AL P/N 6425 Ignition Control', no: '6425'),
      _item('bezR', 'Front Right Side Marker Bezel and Housing'),
      _item('bezL', 'Front Left Side Marker Bezel (D4ZB-15A441)'),
      _item('coil', 'MSD P/N 8202 Ignition Coil', no: '8202'),
      _item('relay', 'Starter Solenoid (Tuff Stuff 7311)', no: '7311'),
      _item('other', 'MSD 6AL P/N 6425 Ignition Control', no: '6425', car: 'p'),
    ];
    test('pairs same numbers and similar names, never left with right', () {
      final s = spareSuggestions(_car(), lines, items);
      expect(
        [for (final p in s) (p.line.id, p.items.first.id, p.sameNumber)],
        [('box', 'msd', true), ('mLH', 'bezL', false)],
      );
    });
    test('a fitted line or a line with its part already is left alone', () {
      final s = spareSuggestions(_car(), lines, items);
      expect(s.any((p) => p.line.id == 'fit' || p.line.id == 'held'), isFalse);
    });
    test('"not the same" hides the pair', () {
      final s = spareSuggestions(
        _car({
          tidyDismissedField: ['spare:box:msd'],
        }),
        lines,
        items,
      );
      expect(s.any((p) => p.line.id == 'box'), isFalse);
    });
    test('pieces of one part come together', () {
      final s = spareSuggestions(
        _car(),
        [
          _line('aos', {
            'name': 'AOS replacement units',
            'number': '99710713800',
            'place': 'Off the car',
          }),
        ],
        [
          _item(
            'a1',
            'AOS - Secondary OEM (99710713800) #1',
            no: '99710713800',
          ),
          _item(
            'a2',
            'AOS - Secondary OEM (99710713800) #2',
            no: '99710713800',
          ),
        ],
      );
      expect(s.single.items.map((i) => i.id), ['a1', 'a2']);
    });
  });

  group('3. parts for planned work', () {
    final wishes = [
      WishItem('aos', {
        'title': 'Replace AOS',
        'status': 'Planned',
        'parts': '99710703800; 99710713800',
      }),
      WishItem('done', {
        'title': 'Old job',
        'status': 'Done',
        'parts': '99710713800',
      }),
    ];
    final items = [
      _item('gen', 'AOS - Genuine Porsche (99710703801)', no: '99710703801'),
      _item('s1', 'AOS - Secondary OEM (99710713800) #1', no: '99710713800'),
      _item('s2', 'AOS - Secondary OEM (99710713800) #2', no: '99710713800'),
    ];
    test('exact number matches, and a near number is a warning', () {
      final m = needSuggestions(_car(), wishes, items, const {});
      expect(m.length, 2);
      final exact = m.firstWhere((x) => x.exact);
      expect(exact.items.map((i) => i.id), ['s1', 's2']);
      final near = m.firstWhere((x) => !x.exact);
      expect(near.items.single.id, 'gen');
      expect(near.differs, '99710703801');
      expect(near.number, '99710703800');
    });
    test('a part another planned item needs is not offered', () {
      final other = WishItem('w2', {
        'title': 'Spring service',
        'status': 'Open',
        'needs': [
          {
            'k': 'n1',
            'name': 'AOS',
            'items': ['s1', 's2'],
          },
        ],
      });
      final claims = needClaims({
        'm': [other],
      });
      final m = needSuggestions(_car(), wishes, items, claims);
      expect(m.every((x) => !x.exact), isTrue);
    });
    test('the need written keeps the old ones and a free key', () {
      final w = WishItem('w', {
        'title': 'X',
        'needs': [
          {'k': 'n1', 'name': 'Old'},
        ],
      });
      final m = needSuggestions(
        _car(),
        [
          WishItem('w', {...w.data, 'parts': '99710713800'}),
        ],
        items,
        const {},
      ).single;
      final n = needFor(w, m, {'n2'});
      expect(n['k'], 'n3');
      expect(n['qty'], 2);
      expect(n['items'], ['s1', 's2']);
      expect(n['name'], 'AOS - Secondary OEM (99710713800)');
    });
  });

  group('5. wishlist', () {
    test('nearly the same title, not in one package', () {
      final ws = [
        WishItem('a', {'title': 'Lower Ball Joint Replacement', 'parent': 'p'}),
        WishItem('b', {'title': 'Replace lower ball joints'}),
        WishItem('c', {'title': 'Wheel alignment', 'parent': 'p'}),
        WishItem('d', {'title': 'Wheel alignment', 'parent': 'p'}),
        WishItem('e', {'title': 'Install exterior trim'}),
        WishItem('f', {
          'title': 'Install or refurbish exterior trim',
          'distinct': ['e'],
        }),
        WishItem('g', {'title': 'Wheel alignment', 'status': 'Merged'}),
      ];
      expect([for (final d in wishDoubles(ws)) '${d.a.id}${d.b.id}'], ['ab']);
    });
    test('done items with no Work done', () {
      final ws = [
        WishItem('a', {'title': 'Drains', 'status': 'Done'}),
        WishItem('b', {'title': 'Paint', 'status': 'Done', 'job': 'j'}),
        WishItem('c', {'title': 'Emblem', 'status': 'Done'}),
      ];
      expect(
        doneNotRecorded(
          _car({
            tidyDismissedField: ['done:c'],
          }),
          ws,
        ).map((w) => w.id),
        ['a'],
      );
    });
  });

  test('the AI text does not repeat facts already on the card', () {
    final car = _car({'aiFacts': '- VIN: Exact VIN not recovered'});
    final build = [
      _line('vin', {
        'name': 'VIN',
        'note': 'Exact VIN not recovered',
        'kind': 'fact',
        'place': 'Fitted',
        'system': 'General',
      }),
      _line('crank', {
        'name': 'Crankshaft balance',
        'number': '2MA',
        'kind': 'fact',
        'place': 'Fitted',
        'system': 'General',
      }),
    ];
    final text = aiBrief(
      car: car,
      data: BriefData(
        system: null,
        build: build,
        items: const [],
        jobs: const [],
        wishes: const [],
        maint: const [],
        notes: const [],
      ),
      parts: const BriefParts(),
    );
    expect('VIN: Exact VIN not recovered'.allMatches(text).length, 1);
    expect(text, contains('Crankshaft balance · 2MA'));
  });

  testWidgets('the page links ticked spares and adds parts needed', (t) async {
    t.view.physicalSize = const Size(1200, 4000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    late FakeFirebaseFirestore db;
    late Store st;
    await t.runAsync(() async {
      db = FakeFirebaseFirestore();
      final m = carDoc(db, 'm');
      await m.set({'name': 'Mustang', 'currency': 'USD', 'ord': 1});
      await m.collection('build').doc('box').set({
        'name': 'Ignition control box',
        'number': '6425',
        'place': 'Off the car',
        'confidence': 'Confirmed',
      });
      await m.collection('build').doc('reg').set({
        'name': 'Registration',
        'note': '1976 Ford Mustang II Ghia',
        'kind': 'fact',
        'place': 'Fitted',
        'confidence': 'Confirmed',
      });
      await m.collection('wish').doc('ign').set({
        'title': 'Complete ignition system',
        'status': 'Planned',
        'parts': 'MSD 8202',
      });
      await col(db, 'inventory').doc('msd').set({
        'name': 'MSD 6AL P/N 6425 Ignition Control',
        'partNo': '6425',
        'state': 'In stock',
        'carId': 'm',
      });
      await col(db, 'inventory').doc('coil').set({
        'name': 'MSD P/N 8202 Ignition Coil',
        'partNo': '8202',
        'state': 'In stock',
        'carId': 'm',
      });
      st = Store('u', db: db)
        ..syncWait = const Duration(milliseconds: 300)
        ..serverGet = (q) => q.get();
      st.start();
      await settleDown();
    });
    await t.pumpWidget(
      StoreScope(
        store: st,
        child: const MaterialApp(home: TidyCarPage(carId: 'm')),
      ),
    );
    await t.pumpAndSettle();
    expect(tidyCountOf(st, st.car('m')!), 3);
    expect(find.text('CAR FACTS FOR AI (1)'), findsOneWidget);
    expect(find.text('SAME SPARE IN TWO LISTS (1)'), findsOneWidget);
    expect(find.text('PARTS FOR PLANNED WORK (1)'), findsOneWidget);
    // Facts start unticked: nothing to add until one is ticked.
    expect(find.text('Add to Car facts for AI (0)'), findsOneWidget);

    await t.tap(find.text('Link (1)'));
    await t.runAsync(settleDown);
    await t.pumpAndSettle();
    await t.tap(find.text('Add as parts needed (1)'));
    await t.runAsync(settleDown);
    await t.pumpAndSettle();
    await t.tap(find.text('Registration: 1976 Ford Mustang II Ghia'));
    await t.pumpAndSettle();
    await t.tap(find.text('Add to Car facts for AI (1)'));
    await t.runAsync(settleDown);
    await t.pumpAndSettle();

    await t.runAsync(() async {
      final m = carDoc(db, 'm');
      final box = (await m.collection('build').doc('box').get()).data()!;
      expect(box['items'], ['msd']);
      final msd = (await col(db, 'inventory').doc('msd').get()).data()!;
      expect(msd['state'], 'In stock'); // still a spare
      final ign = (await m.collection('wish').doc('ign').get()).data()!;
      expect((ign['needs'] as List).single['items'], ['coil']);
      final car = (await m.get()).data()!;
      expect(car['aiFacts'], '- Registration: 1976 Ford Mustang II Ghia');
    });
    await t.pumpAndSettle();
    expect(find.text('Nothing to tidy on this car.'), findsOneWidget);
  });

  testWidgets('a unit fact moves into the unit note; photos follow', (t) async {
    t.view.physicalSize = const Size(1200, 4000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    late FakeFirebaseFirestore db;
    late Store st;
    await t.runAsync(() async {
      db = FakeFirebaseFirestore();
      final m = carDoc(db, 'm');
      await m.set({'name': 'Mustang', 'currency': 'USD', 'ord': 1});
      final b = m.collection('build');
      await b.doc('v8').set({
        'name': 'V8 Engine assembly',
        'place': 'Off the car',
        'system': 'Engine',
        'note': 'Rebuilt',
        'confidence': 'Confirmed',
      });
      await b.doc('crank').set({
        'name': 'Crankshaft balance',
        'number': '2MA',
        'kind': 'fact',
        'place': 'Off the car',
        'on': 'v8',
        'confidence': 'Confirmed',
      });
      await m.collection('photos').doc('ph').set({
        'url': 'https://x/crank.jpg',
        'tarih': '2026-12-01',
        'items': ['crank'],
      });
      st = Store('u', db: db)
        ..syncWait = const Duration(milliseconds: 300)
        ..serverGet = (q) => q.get();
      st.start();
      await settleDown();
    });
    await t.pumpWidget(
      StoreScope(
        store: st,
        child: const MaterialApp(home: TidyCarPage(carId: 'm')),
      ),
    );
    await t.pumpAndSettle();
    expect(
      find.text('FACTS ABOUT ONE ENGINE, GEARBOX OR AXLE (1)'),
      findsOneWidget,
    );
    expect(find.text('CAR FACTS FOR AI (1)'), findsNothing);
    await t.tap(find.text('Move (1)'));
    await t.runAsync(settleDown);
    await t.pumpAndSettle();
    await t.runAsync(() async {
      final m = carDoc(db, 'm');
      final v8 = (await m.collection('build').doc('v8').get()).data()!;
      expect(v8['note'], 'Rebuilt\nCrankshaft balance: 2MA');
      expect((await m.collection('build').doc('crank').get()).exists, isFalse);
      final ph = (await m.collection('photos').doc('ph').get()).data()!;
      expect(ph['items'], ['v8']);
    });
  });
}
