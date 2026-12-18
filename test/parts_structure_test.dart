// Parts list structure (owner 2026-12-15). The Mustang II's search showed
// "Previous exterior colour", "Engine identification" and "Engine
// markings" as parts, the V6's timing cover and intake manifold on the
// car on their own, and "Drivetrain" covering both the engine and the
// gearbox. Facts are now their own kind, pieces sit on their unit and
// leave with it, Drivetrain is Engine / Transmission / Driveline, and the
// owner ticks each move on a check page. Screens: SHOTS=1 flutter test
// test/parts_structure_test.dart --update-goldens.

import 'package:carprojects/models.dart';
import 'package:carprojects/screens/build_sheet.dart' show BuildItemPage;
import 'package:carprojects/screens/parts_map.dart';
import 'package:carprojects/screens/part_record.dart';
import 'package:carprojects/screens/search.dart';
import 'package:carprojects/screens/tidy_parts_page.dart';
import 'package:carprojects/store.dart';
import 'package:carprojects/systems.dart';
import 'package:carprojects/tidy_parts.dart';
import 'package:carprojects/part_history.dart' show effectiveEvents;
import 'package:cloud_firestore/cloud_firestore.dart' show SetOptions;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'parts_first_test.dart' show loadFonts, shots, tapIn;
import 'stage3_test.dart' show carDoc, col, garage, settleDown;

BuildItem bi(String id, Map<String, dynamic> m) => BuildItem(id, m);

/// The Mustang ('m') as in the owner's screenshot, plus the gearbox and
/// axle side still filed under the old Drivetrain.
Future<(FakeFirebaseFirestore, Store)> mustangList() async {
  final (db, st) = await garage();
  await carDoc(
    db,
    'm',
  ).set({'name': "74' Ford Mustang II", 'year': 1974}, SetOptions(merge: true));
  final b = carDoc(db, 'm').collection('build');
  const v6 = 'Engine: 2.8 V6';
  for (final (id, m) in <(String, Map<String, dynamic>)>[
    ('v6', {'name': 'V6 Engine assembly', 'unit': v6, 'system': 'Engine'}),
    (
      'colour',
      {
        'name': 'Previous exterior colour',
        'place': 'Off the car',
        'system': 'Body & exterior',
      },
    ),
    ('ident', {'name': 'Engine identification', 'unit': v6}),
    ('marks', {'name': 'Engine markings', 'number': '24 G / E / 4 74'}),
    ('tc', {'name': 'Timing cover', 'number': '74TM-6059-AA', 'unit': v6}),
    ('im', {'name': 'Intake manifold', 'number': '75TF-9425-AA'}),
    ('alt', {'name': 'Alternator', 'system': 'Electrical'}),
    ('rad', {'name': 'Radiator', 'system': 'Engine'}),
    ('gb', {'name': 'Toploader 3-speed gearbox', 'system': 'Drivetrain'}),
    ('clutch', {'name': 'Clutch kit', 'system': 'Drivetrain'}),
    ('shift', {'name': 'Hurst shifter', 'system': 'Drivetrain'}),
    ('axle', {'name': 'Rear axle 8"', 'system': 'Drivetrain'}),
    ('ds', {'name': 'Driveshaft', 'system': 'Drivetrain'}),
    ('trim2', {'name': 'Door trim', 'unit': 'Body'}),
  ]) {
    await b.doc(id).set({'place': 'Fitted', ...m});
  }
  await settleDown();
  return (db, st);
}

Future<(FakeFirebaseFirestore, Store)> withV8() async {
  final (db, st) = await mustangList();
  final b = carDoc(db, 'm').collection('build');
  const off = {'place': 'Off the car', 'fate': 'Waiting to be fitted'};
  for (final (id, m) in <(String, Map<String, dynamic>)>[
    ('v8a', {'name': 'V8 Engine assembly', 'number': 'E0AE D3 ??'}),
    (
      'v8b',
      {
        'name': 'V8 Engine block',
        'number': 'E0AE-D3C',
        'note': 'Block casting',
      },
    ),
    ('heads', {'name': 'Cylinder heads', 'number': 'D1OE-AA'}),
    ('tc8', {'name': 'Timing cover', 'number': 'D4OE-6069-AA'}),
    ('clA', {'name': 'Clutch assembly', 'system': 'Engine'}),
  ]) {
    await b.doc(id).set({...off, ...m});
  }
  await carDoc(db, 'm').collection('photos').doc('ph').set({
    'url': 'x',
    'items': ['v8b'],
    'role': 'Part number',
  });
  await col(db, 'inventory').doc('blk').set({
    'name': '302 block',
    'state': 'In stock',
    'carId': 'm',
    'slot': 'v8b',
  });
  await settleDown();
  return (db, st);
}

Future<Map<String, dynamic>> line(FakeFirebaseFirestore db, String id) async =>
    (await carDoc(db, 'm').collection('build').doc(id).get()).data()!;

void main() {
  group('Drivetrain is split in three', () {
    test('eight systems; an old Drivetrain reads from its own words', () {
      expect(systems, contains('Transmission'));
      expect(systems, contains('Driveline'));
      expect(systems, isNot(contains('Drivetrain')));
      expect(systems.length, 8);
      expect(systemName('Drivetrain', 'Toploader gearbox'), 'Transmission');
      expect(systemName('Drivetrain', 'Clutch disc'), 'Transmission');
      expect(systemName('Drivetrain', 'Hurst shifter'), 'Transmission');
      expect(systemName('Drivetrain', 'Rear axle 8"'), 'Driveline');
      expect(systemName('Drivetrain', 'Driveshaft'), 'Driveline');
      expect(systemName('Drivetrain', 'Differential'), 'Driveline');
      expect(systemName('Drivetrain', 'V6 Engine assembly'), 'Engine');
      expect(systemName('Drivetrain', 'Timing cover'), 'Engine');
      expect(systemName('Drivetrain', 'Something'), 'Transmission');
      expect(systemOf('Gearbox'), 'Transmission');
      expect(systemOf('Rear axle'), 'Driveline');
      expect(systemOf('Drivetrain', 'Propshaft'), 'Driveline');
    });

    test('a stored Drivetrain line is flagged until confirmed', () {
      final b = bi('x', {'name': 'Clutch kit', 'system': 'Drivetrain'});
      expect(b.system, 'Transmission');
      expect(b.oldSystem, isTrue);
      expect(
        bi('y', {'name': 'Clutch', 'system': 'Transmission'}).oldSystem,
        isFalse,
      );
      final also = bi('z', {
        'name': 'Engine mount',
        'system': 'Engine',
        'also': ['Drivetrain'],
      });
      expect(also.also, ['Transmission']);
      expect(also.oldSystem, isTrue);
    });
  });

  group('facts, units and the check list', () {
    test('a fact is not a part', () {
      final f = bi('f', {'name': 'Engine markings', 'kind': 'fact'});
      expect(f.isFact, isTrue);
      expect(f.isPart, isFalse);
      expect(looksLikeFact(bi('a', {'name': 'Engine identification'})), isTrue);
      expect(
        looksLikeFact(bi('a', {'name': 'Previous exterior colour'})),
        isTrue,
      );
      expect(looksLikeFact(bi('a', {'name': 'Timing cover'})), isFalse);
      expect(looksLikeFact(bi('a', {'name': 'Licence plate light'})), isFalse);
    });

    test('units: engines, gearboxes, axles, not their mounts', () {
      final l = <BuildItem>[];
      bool unit(String n) => isUnitLine(bi('u', {'name': n}), l);
      expect(unit('V6 Engine assembly'), isTrue);
      expect(unit('SBF 302 V8'), isTrue);
      expect(unit('Toploader 3-speed gearbox'), isTrue);
      expect(unit('Rear axle 8"'), isTrue);
      expect(unit('Engine mounts'), isFalse);
      expect(unit('Engine identification'), isFalse);
      expect(unit('Timing cover'), isFalse);
    });

    test('the Mustang list: what the check page proposes', () async {
      final (_, st) = await mustangList();
      final p = {for (final x in tidyProposals(st.buildOf('m'))) x.line.id: x};
      expect(p['colour']!.kind, TidyKind.fact);
      expect(p['colour']!.unit, isNull);
      expect(p['ident']!.kind, TidyKind.fact);
      expect(p['ident']!.unit!.id, 'v6');
      expect(p['marks']!.unit!.id, 'v6');
      for (final id in ['tc', 'im', 'alt']) {
        expect(p[id]!.kind, TidyKind.onUnit, reason: id);
        expect(p[id]!.unit!.id, 'v6', reason: id);
      }
      expect(p['clutch']!.unit!.id, 'gb');
      expect(p['shift']!.unit!.id, 'gb');
      expect(p['clutch']!.changes(), {'on': 'gb', 'system': 'Transmission'});
      expect(p['gb']!.kind, TidyKind.refile);
      expect(p['gb']!.system, 'Transmission');
      expect(p['axle']!.system, 'Driveline');
      expect(p['ds']!.system, 'Driveline');
      // Radiator is on the car, not on the engine; the V6 is fine.
      expect(p.containsKey('rad'), isFalse);
      expect(p.containsKey('v6'), isFalse);
      // The second Door trim is flagged, not changed.
      expect(doubleCounts(st.buildOf('m')).single.lines.length, 2);
    });

    test('ticked moves are written; nothing else changes', () async {
      final (db, st) = await mustangList();
      final before = await line(db, 'rad');
      final p = tidyProposals(st.buildOf('m'));
      await st.tidyBuild('m', [
        for (final x in p)
          if (x.line.id != 'alt') (x.line, x.changes()),
      ]);
      await settleDown();
      expect((await line(db, 'ident'))['kind'], 'fact');
      expect((await line(db, 'ident'))['on'], 'v6');
      expect((await line(db, 'colour'))['kind'], 'fact');
      expect((await line(db, 'colour'))['on'], '');
      expect((await line(db, 'tc'))['on'], 'v6');
      expect((await line(db, 'tc'))['number'], '74TM-6059-AA');
      expect((await line(db, 'gb'))['system'], 'Transmission');
      expect((await line(db, 'ds'))['system'], 'Driveline');
      expect((await line(db, 'alt'))['on'], isNull); // left unticked
      expect(await line(db, 'rad'), before);
      final lines = st.buildOf('m');
      expect(
        lines.where((b) => b.isPart).map((b) => b.id),
        isNot(contains('marks')),
      );
      expect(tidyProposals(lines).map((x) => x.line.id), ['alt']);
    });

    test('the V6 comes off: what sits on it comes off too', () async {
      final (db, st) = await mustangList();
      await st.tidyBuild('m', [
        for (final x in tidyProposals(st.buildOf('m'))) (x.line, x.changes()),
      ]);
      await settleDown();
      final v6 = st.buildOf('m').firstWhere((b) => b.id == 'v6');
      st.saveBuild('m', {
        'name': v6.name,
        'unit': v6.unit,
        'system': v6.system,
        'place': 'Off the car',
        'fate': 'Keep as spare',
        'removedOn': '2026-12-20',
      }, id: 'v6');
      await settleDown();
      for (final id in ['tc', 'im', 'alt']) {
        final m = await line(db, id);
        expect(m['place'], 'Off the car', reason: id);
        expect(m['fate'], 'Keep as spare', reason: id);
        expect(m['removedOn'], '2026-12-20', reason: id);
      }
      // Facts describe it wherever it is; the radiator stays on the car.
      expect((await line(db, 'ident'))['place'], 'Fitted');
      expect((await line(db, 'rad'))['place'], 'Fitted');
      // Deleting the V6 leaves its pieces, straight on the car.
      st.deleteBuild('m', st.buildOf('m').firstWhere((b) => b.id == 'v6'));
      await settleDown();
      expect((await line(db, 'tc'))['on'], '');
    });

    test('a piece can be put on a unit and taken off it by hand', () async {
      final (db, st) = await mustangList();
      final rad = st.buildOf('m').firstWhere((b) => b.id == 'rad');
      st.setBuildOn('m', rad, 'v6');
      await settleDown();
      expect((await line(db, 'rad'))['on'], 'v6');
      st.setBuildOn('m', st.buildOf('m').firstWhere((b) => b.id == 'rad'), '');
      await settleDown();
      expect((await line(db, 'rad'))['on'], '');
      st.setBuildFact('m', rad, true);
      await settleDown();
      expect((await line(db, 'rad'))['kind'], 'fact');
    });

    test('search: parts by system, pieces say what they are on', () async {
      final (_, st) = await mustangList();
      await st.tidyBuild('m', [
        for (final x in tidyProposals(st.buildOf('m'))) (x.line, x.changes()),
      ]);
      await settleDown();
      final parts = searchGarage(st, '', car: 'm', kind: 'Parts');
      final names = parts.map((h) => h.title).toList();
      expect(names, isNot(contains('Previous exterior colour')));
      expect(names, isNot(contains('Engine markings')));
      final tc = parts.firstWhere((h) => h.title == 'Timing cover');
      expect(tc.sub, contains('on V6 Engine assembly'));
      expect(tc.system, 'Engine');
      // The alternator is Electrical but sits on the V6: listed with it.
      expect(parts.firstWhere((h) => h.title == 'Alternator').system, 'Engine');
      expect(
        parts.firstWhere((h) => h.title.startsWith('Toploader')).system,
        'Transmission',
      );
      expect(
        parts.firstWhere((h) => h.title == 'Driveshaft').system,
        'Driveline',
      );
      // The V6 is followed by what sits on it.
      final i = names.indexOf('V6 Engine assembly');
      expect(names.sublist(i + 1, i + 4).toSet(), {
        'Timing cover',
        'Intake manifold',
        'Alternator',
      });
      final facts = searchGarage(st, '', car: 'm', kind: 'Facts');
      expect(facts.map((h) => h.title).toSet(), {
        'Previous exterior colour',
        'Engine identification',
        'Engine markings',
      });
    });
  });

  test('starter motor is no unit; relays stay off the engine', () async {
    final (db, st) = await mustangList();
    final b = carDoc(db, 'm').collection('build');
    for (final (id, m) in <(String, Map<String, dynamic>)>[
      ('sm', {'name': 'Starter motor', 'system': 'Electrical'}),
      ('plugs', {'name': 'Spark plugs', 'number': '2238'}),
      ('r1', {'name': 'Starter relay', 'number': '7311'}),
      ('r2', {'name': 'Starter relay', 'number': 'B6AZ-11450-A'}),
    ]) {
      await b.doc(id).set({'place': 'Fitted', 'system': 'Electrical', ...m});
    }
    await settleDown();
    final lines = st.buildOf('m');
    expect(isUnitLine(lines.firstWhere((x) => x.id == 'sm'), lines), isFalse);
    final p = {for (final x in tidyProposals(lines)) x.line.id: x};
    expect(p['plugs']!.unit!.id, 'v6');
    expect(p['sm']!.unit!.id, 'v6'); // the starter bolts to the engine
    expect(p.containsKey('r1'), isFalse);
    expect(p.containsKey('r2'), isFalse);
    final d = doubleCounts(lines).where((d) => d.what == 'Starter relay');
    // One fitted gearbox per car: a second fitted gearbox line is flagged.
    await b.doc('case').set({
      'name': 'Transmission casing',
      'number': 'RF-D5ZR-7006-BA',
      'place': 'Fitted',
      'system': 'Transmission',
    });
    await settleDown();
    final g = doubleCounts(st.buildOf('m')).where((d) => d.sameUnit);
    expect(g.single.lines.map((x) => x.id).toSet(), {'gb', 'case'});
    expect(d.single.lines.map((x) => x.id).toSet(), {'r1', 'r2'});
    // Two relays both kept as spares are two spares, not one twice.
    for (final id in ['r1', 'r2']) {
      await b.doc(id).update({'place': 'Off the car', 'fate': 'Keep as spare'});
    }
    await settleDown();
    expect(
      doubleCounts(st.buildOf('m')).where((d) => d.what == 'Starter relay'),
      isEmpty,
    );
  });

  test('an oil filter on the V6 and one on the V8 are two parts', () async {
    final (db, st) = await withV8();
    final b = carDoc(db, 'm').collection('build');
    await b.doc('of6').set({
      'name': 'Oil filter',
      'number': 'HM8A',
      'system': 'Engine',
      'place': 'Fitted',
      'on': 'v6',
    });
    await b.doc('of8').set({
      'name': 'Oil filter',
      'number': 'HM8A',
      'system': 'Engine',
      'place': 'Fitted',
      'on': 'v8a',
    });
    await settleDown();
    expect(
      doubleCounts(st.buildOf('m')).where((d) => d.what == 'Oil filter'),
      isEmpty,
    );
  });

  test('a part on a part sits right under it in the tree', () async {
    final (db, st) = await mustangList();
    final b = carDoc(db, 'm').collection('build');
    for (final (id, m) in <(String, Map<String, dynamic>)>[
      ('fs', {'name': 'Front suspension'}),
      ('lca', {'name': 'Front lower control arms', 'on': 'fs'}),
      ('cs', {'name': 'Front coil springs', 'on': 'fs'}),
      ('bj', {'name': 'Front lower ball joints', 'on': 'lca'}),
    ]) {
      await b.doc(id).set({'place': 'Fitted', 'system': 'Chassis', ...m});
    }
    await settleDown();
    final tree = treeLinesOn('fs', st.buildOf('m'));
    final ids = [for (final (x, _) in tree) x.id];
    expect(ids.indexOf('bj'), ids.indexOf('lca') + 1);
    expect(tree.firstWhere((e) => e.$1.id == 'bj').$2, 2);
    expect(allLinesOn('fs', st.buildOf('m')).length, 3);
  });

  test('"Engine bay" is a body area, not a second engine', () {
    final lines = [
      bi('bay', {
        'name': 'Engine bay and body panels',
        'system': 'Body & exterior',
        'place': 'Fitted',
      }),
      bi('pan', {'name': 'Inner fender', 'on': 'bay', 'place': 'Fitted'}),
      bi('v6', {
        'name': 'V6 Engine assembly',
        'system': 'Engine',
        'place': 'Fitted',
      }),
      bi('hose', {'name': 'Oil filter', 'on': 'v6', 'place': 'Fitted'}),
    ];
    expect(unitSystem(lines.first), 'Body & exterior');
    expect(sameUnit(lines.first, lines[2]), isFalse);
    expect(doubleCounts(lines).where((d) => d.sameUnit), isEmpty);
  });

  test('a "Fuel system" in the Engine group is not a second engine', () {
    final lines = [
      bi('fs', {'name': 'Fuel system', 'system': 'Engine', 'place': 'Fitted'}),
      bi('tank', {'name': 'Fuel tank', 'on': 'fs', 'place': 'Fitted'}),
      bi('ex', {
        'name': 'Exhaust system',
        'system': 'Engine',
        'place': 'Fitted',
      }),
      bi('muf', {'name': 'Muffler', 'on': 'ex', 'place': 'Fitted'}),
      bi('v6', {
        'name': 'V6 Engine assembly',
        'system': 'Engine',
        'place': 'Fitted',
      }),
      bi('pump', {'name': 'Oil pump', 'on': 'v6', 'place': 'Fitted'}),
    ];
    expect(sameUnit(lines.first, lines[4]), isFalse);
    expect(sameUnit(lines[2], lines[4]), isFalse);
    expect(sameUnit(lines.first, lines[2]), isFalse);
    expect(doubleCounts(lines).where((d) => d.sameUnit), isEmpty);
  });

  test('one Status list: same stored place and fate, plain words', () {
    BuildItem l(String place, [String fate = '']) =>
        bi('x', {'name': 'X', 'place': place, 'fate': fate});
    expect(l('Fitted').status, 'On the car');
    expect(
      l('Off the car', 'Waiting to be fitted').status,
      'Bought, waiting to fit',
    );
    expect(l('Off the car', 'Keep as spare').status, 'Spare (keep)');
    expect(l('Spare').status, 'Spare (keep)');
    expect(l('Off the car').status, 'Taken off');
    expect(l('Off the car', 'Gone').status, 'Taken off: thrown away');
    expect(l('Not fitted').status, "Car doesn't have it");
    // Every choice stores what the old choices stored.
    for (final s in lineStatuses) {
      final (p, f) = placeFateOf(s, '');
      expect(partStatusOf(p, f), s);
    }
    expect(placeFateOf('Taken off', 'For sale'), ('Off the car', 'For sale'));
    expect(placeFateOf('Taken off', 'Keep as spare'), ('Off the car', ''));
  });

  group('one engine on two lines (V8 assembly and block)', () {
    test('flagged as one unit twice; its pieces wait for the merge', () async {
      final (_, st) = await withV8();
      final lines = st.buildOf('m');
      expect(
        isUnitLine(lines.firstWhere((b) => b.id == 'clA'), lines),
        isFalse,
      );
      final d = doubleCounts(lines).firstWhere((d) => d.sameUnit);
      expect(d.lines.map((b) => b.id).toSet(), {'v8a', 'v8b'});
      expect(keepOf(d.lines, lines).id, 'v8a');
      final ids = tidyProposals(lines).map((p) => p.line.id);
      expect(ids, isNot(contains('heads')));
      expect(ids, isNot(contains('tc8')));
      // The fitted V6 and the V8 off the car are not the same engine.
      expect(doubleCounts(lines).where((d) => d.sameUnit).length, 1);
    });

    test('merge: the block line goes into the assembly', () async {
      final (db, st) = await withV8();
      final lines = st.buildOf('m');
      final a = lines.firstWhere((b) => b.id == 'v8a');
      final b = lines.firstWhere((b) => b.id == 'v8b');
      await st.mergeBuild('m', a, b);
      await settleDown();
      final kept = await line(db, 'v8a');
      expect(kept['number'], 'E0AE D3 ?? / E0AE-D3C');
      expect(kept['note'], 'V8 Engine block: Block casting');
      expect(kept['place'], 'Off the car');
      expect(
        (await carDoc(db, 'm').collection('build').doc('v8b').get()).exists,
        isFalse,
      );
      final ph = await carDoc(db, 'm').collection('photos').doc('ph').get();
      expect(ph.data()!['items'], ['v8a']);
      expect(
        (await col(db, 'inventory').doc('blk').get()).data()!['slot'],
        'v8a',
      );
      // Now the V8's heads and timing cover are offered onto it.
      final p = {for (final x in tidyProposals(st.buildOf('m'))) x.line.id: x};
      expect(p['heads']!.unit!.id, 'v8a');
      expect(p['tc8']!.unit!.id, 'v8a');
    });
  });

  group('screens', () {
    Future<Store> open(
      WidgetTester t,
      Widget Function(Store) page, {
      Future<(FakeFirebaseFirestore, Store)> Function() data = mustangList,
    }) async {
      if (shots) await t.runAsync(loadFonts);
      t.view.physicalSize = const Size(1236, 2700);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      late Store st;
      await t.runAsync(() async {
        final (_, s) = await data();
        st = s;
      });
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          debugShowCheckedModeBanner: false,
          builder: (c, child) => StoreScope(store: st, child: child!),
          home: Builder(
            builder: (c) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () =>
                      Navigator.of(c)
                          .push(MaterialPageRoute(builder: (_) => page(st))),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      return st;
    }

    Future<void> shot(WidgetTester t, String name) async {
      if (!shots) return;
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/parts_structure/$name.png'),
      );
    }

    Future<void> settle(WidgetTester t) async {
      await t.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await settleDown();
      });
      await t.pumpAndSettle();
    }

    Car mustang(Store st) => st.car('m')!;

    testWidgets('check page: tick, move, the list is tidy', (t) async {
      final st = await open(t, (s) => TidyPartsPage(car: mustang(s)));
      expect(find.text('FACTS, NOT PARTS (3)'), findsOneWidget);
      expect(
        find.textContaining('Becomes a fact on V6 Engine assembly'),
        findsNWidgets(2),
      );
      await shot(t, '2-check-page');
      await t.scrollUntilVisible(
        find.text('FILED UNDER THE OLD DRIVETRAIN (3)'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      await shot(t, '3-check-page-drivetrain');
      await t.tap(find.text('Move 11 ticked lines'));
      await settle(t);
      expect(tidyProposals(st.buildOf('m')), isEmpty);
    });

    testWidgets('parts map: "Not fitted" lines can be opened and deleted', (
      t,
    ) async {
      await open(
        t,
        (s) => PartsMapPage(car: mustang(s)),
        data: () async {
          final r = await mustangList();
          await carDoc(r.$1, 'm').collection('build').doc('rad0').set({
            'name': 'Radiator',
            'system': 'Engine',
            'place': 'Not fitted',
            'note': 'Current V6 cooling-system radiator',
          });
          await settleDown();
          return r;
        },
      );
      final row = find.byKey(const ValueKey('not-fitted-Engine'));
      await t.scrollUntilVisible(
        row,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Not fitted (1)'), findsOneWidget);
      await t.drag(find.byType(Scrollable).first, const Offset(0, -400));
      await t.pumpAndSettle();
      await tapIn(t, find.text('Not fitted (1)'));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.text('Current V6 cooling-system radiator'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Current V6 cooling-system radiator'), findsOneWidget);
      await shot(t, '14-not-fitted-row');
      await t.tap(find.text('Current V6 cooling-system radiator'));
      await t.pumpAndSettle();
      expect(find.byType(BuildItemPage), findsOneWidget);
    });

    testWidgets('part editor: one Status row; only "Taken off" asks more', (
      t,
    ) async {
      final st = await open(
        t,
        (s) => BuildItemPage(
          car: mustang(s),
          item: s.buildOf('m').firstWhere((b) => b.id == 'rad'),
        ),
      );
      final status = find.byKey(const Key('part-status'));
      await t.scrollUntilVisible(
        status,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.drag(find.byType(Scrollable).first, const Offset(0, -200));
      await t.pumpAndSettle();
      expect(find.text('Installation status'), findsNothing);
      expect(find.byKey(const Key('taken-off-fate')), findsNothing);
      await tapIn(t, find.text('Taken off'));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('taken-off-fate')), findsOneWidget);
      expect(find.text('Thrown away'), findsOneWidget);
      await shot(t, '15-status-taken-off');
      await tapIn(t, find.text('Bought, waiting to fit'));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('taken-off-fate')), findsNothing);
      await shot(t, '16-status-bought');
      await t.scrollUntilVisible(
        find.text('Save'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Save'));
      await settle(t);
      final r = st.buildOf('m').firstWhere((b) => b.id == 'rad');
      expect((r.place, r.fate), ('Off the car', 'Waiting to be fitted'));
    });

    testWidgets('parts map after the check', (t) async {
      final st = await open(t, (s) => PartsMapPage(car: mustang(s)));
      await t.runAsync(() async {
        await st.tidyBuild('m', [
          for (final x in tidyProposals(st.buildOf('m'))) (x.line, x.changes()),
        ]);
        await settleDown();
      });
      await t.pumpAndSettle();
      // The V6's parts are hidden under it until opened.
      expect(find.text('Timing cover'), findsNothing);
      expect(find.textContaining('5 on it'), findsOneWidget);
      await shot(t, '4a-parts-map-closed');
      await t.tap(find.byKey(const ValueKey('open-v6')));
      await t.pumpAndSettle();
      expect(find.text('Timing cover'), findsOneWidget);
      // The V6's numbers are shown on it, as facts.
      expect(find.text('Engine identification'), findsOneWidget);
      expect(find.text('Previous exterior colour'), findsNothing);
      await shot(t, '4-parts-map-engine');
      // Each line has its own pencil.
      await t.tap(find.byKey(const ValueKey('edit-tc')));
      await t.pumpAndSettle();
      expect(find.text('Timing cover'), findsWidgets);
      expect(find.text('Casting / part numbers'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.text('Transmission'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tapIn(t, find.text('Transmission'));
      await t.pumpAndSettle();
      await tapIn(t, find.byKey(const ValueKey('open-gb')));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.text('Clutch kit'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      expect(find.text('Clutch kit'), findsOneWidget);
      await shot(t, '5-parts-map-transmission');
      // Add a part straight onto the gearbox: it opens filled in.
      await tapIn(t, find.byKey(const ValueKey('add-on-gb')));
      await t.pumpAndSettle();
      expect(find.text('New part'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, 'Speedometer gear');
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.text('Save'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Save'));
      await settle(t);
      final g = st.buildOf('m').firstWhere((b) => b.name == 'Speedometer gear');
      expect(g.on, 'gb');
      expect(g.system, 'Transmission');
    });

    testWidgets('V6 page: parts on it and facts about it', (t) async {
      final st = await open(t, (s) => SearchPage(car: 'm', kind: 'Parts'));
      await shot(t, '1-search-before');
      await t.runAsync(() async {
        await st.tidyBuild('m', [
          for (final x in tidyProposals(st.buildOf('m'))) (x.line, x.changes()),
        ]);
        await settleDown();
      });
      await t.pumpAndSettle();
      await shot(t, '6-search-after');
      await t.tap(find.text('V6 Engine assembly'));
      await t.pumpAndSettle();
      expect(find.byType(PartRecordPage), findsOneWidget);
      await t.scrollUntilVisible(
        find.text('Facts about it (2)'),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await t.pumpAndSettle();
      expect(find.text('On it (3)'), findsOneWidget);
      await shot(t, '7-v6-page');
    });

    testWidgets('check page: the V8 twice, merge offered', (t) async {
      final st = await open(
        t,
        (s) => TidyPartsPage(car: mustang(s)),
        data: withV8,
      );
      final merge = find.byKey(const ValueKey('merge-v8b'));
      await t.scrollUntilVisible(
        merge,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.drag(find.byType(Scrollable).first, const Offset(0, -500));
      await t.pumpAndSettle();
      expect(
        find.text('Merge V8 Engine block into V8 Engine assembly'),
        findsOneWidget,
      );
      await shot(t, '8-check-v8-twice');
      await t.ensureVisible(merge);
      await t.tap(merge);
      await t.pumpAndSettle();
      await shot(t, '9-merge-confirm');
      await t.tap(find.text('Merge').last);
      await settle(t);
      expect(st.buildOf('m').any((b) => b.id == 'v8b'), isFalse);
    });

    testWidgets('fit a part I have: search, best match first', (t) async {
      late Store st;
      st = await open(t, (s) {
        st = s;
        return BuildItemPage(
          car: mustang(s),
          item: s.buildOf('m').firstWhere((b) => b.id == 'tc'),
        );
      });
      await t.runAsync(() async {
        final db = st.db as FakeFirebaseFirestore;
        for (final (id, m) in <(String, Map<String, dynamic>)>[
          ('w1', {'name': 'Wiper blade', 'brand': 'Bosch'}),
          (
            'tcn',
            {
              'name': 'Timing cover',
              'partNo': 'D4OE-6069-AA',
              'brand': 'Ford',
              'location': 'Shelf B',
            },
          ),
          ('gk', {'name': 'Timing cover gasket', 'brand': 'Fel-Pro'}),
          ('al', {'name': 'Alternator bracket'}),
        ]) {
          await col(db, 'inventory').doc(id).set({
            'state': 'In stock',
            'carId': 'm',
            'createdAt': '2026-12-01',
            ...m,
          });
        }
        await settleDown();
      });
      await t.pumpAndSettle();
      final fit = find.text('Fit a part I have…');
      await t.scrollUntilVisible(
        fit,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.tap(fit);
      await t.pumpAndSettle();
      expect(find.text('Which part goes on Timing cover?'), findsOneWidget);
      final tiles = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(ListTile),
      );
      expect(
        (t.widget<ListTile>(tiles.first).title as Text).data,
        'Timing cover',
      );
      expect(find.textContaining('D4OE-6069-AA · Ford'), findsOneWidget);
      await shot(t, '10-fit-a-part');
      await t.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'bosch',
      );
      await t.pumpAndSettle();
      expect(tiles, findsOneWidget);
      expect(find.text('Wiper blade'), findsOneWidget);
    });

    testWidgets('a spare driveshaft is linked to its line, not fitted', (
      t,
    ) async {
      final st = await open(
        t,
        (s) => BuildItemPage(
          car: mustang(s),
          item: s.buildOf('m').firstWhere((b) => b.id == 'ds2'),
        ),
        data: () async {
          final r = await mustangList();
          await carDoc(r.$1, 'm').collection('build').doc('ds2').set({
            'name': 'Driveshaft (for V8)',
            'system': 'Driveline',
            'place': 'Off the car',
            'fate': 'Waiting to be fitted',
          });
          await col(r.$1, 'inventory').doc('dsx').set({
            'name': 'Driveshaft (to be used for SBF 302)',
            'state': 'In stock',
            'carId': 'm',
            'createdAt': '2026-12-01',
          });
          await settleDown();
          return r;
        },
      );
      await t.pumpAndSettle();
      final link = find.byKey(const Key('link-spare'));
      await t.scrollUntilVisible(
        link,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.tap(link);
      await t.pumpAndSettle();
      await t.tap(find.text('Driveshaft (to be used for SBF 302)').last);
      await settle(t);
      final line = st.buildOf('m').firstWhere((b) => b.id == 'ds2');
      expect(line.items, ['dsx']);
      expect(st.item('dsx')!.state, 'In stock');
      expect(st.item('dsx')!.slot, '');
      expect(find.byKey(const Key('link-spare')), findsOneWidget);
    });

    testWidgets('part page photo: camera, phone or photos in the app', (
      t,
    ) async {
      await open(t, (s) => PartRecordPage(car: mustang(s), itemId: 'gb'));
      await t.tap(find.text('Add a photo of this part'));
      await t.pumpAndSettle();
      expect(find.text('Take a photo'), findsOneWidget);
      expect(find.text('Choose from phone gallery'), findsOneWidget);
      await t.tap(find.byKey(const Key('from-inbox')));
      await t.pumpAndSettle();
      expect(
        find.text('Add photos: Toploader 3-speed gearbox'),
        findsOneWidget,
      );
      expect(find.byTooltip('Bigger photos'), findsOneWidget); // 3 a row
      await t.tap(find.byKey(const Key('grid-size')));
      await t.pumpAndSettle();
      expect(find.byTooltip('More photos'), findsOneWidget); // 2 a row
    });
    testWidgets('tyres: fitted ones on no line can be filed; a wrong fit '
        'goes back to spares when its line is deleted', (t) async {
      final st = await open(
        t,
        (s) => BuildItemPage(
          car: mustang(s),
          item: s.buildOf('m').firstWhere((b) => b.id == 'ty'),
        ),
        data: () async {
          final r = await mustangList();
          await carDoc(r.$1, 'm').collection('build').doc('ty').set({
            'name': 'Tyres (rear)',
            'system': 'Chassis',
            'place': 'Fitted',
            'items': ['t3'],
          });
          for (final (id, st, slot) in [
            ('t1', 'Fitted', ''),
            ('t3', 'Fitted', 'ty'),
          ]) {
            await col(r.$1, 'inventory').doc(id).set({
              'name': 'Tyres (Nankang 245/50 R14) #${id.substring(1)}',
              'state': st,
              'carId': 'm',
              'slot': slot,
              'createdAt': '2026-12-01',
              'history': [
                {
                  'id': 'f$id',
                  'act': 'fitted',
                  'date': '2026-12-10',
                  'car': 'm',
                  'slot': slot,
                },
              ],
            });
          }
          await settleDown();
          return r;
        },
      );
      // Fit a part I have: the fitted tyre on no line is offered first.
      final fit = find.text('Fit a part I have…');
      await t.scrollUntilVisible(
        fit,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.tap(fit);
      await t.pumpAndSettle();
      expect(find.textContaining('already fitted, on no line'), findsOneWidget);
      await t.tap(find.textContaining('already fitted, on no line'));
      await settle(t);
      expect(st.item('t1')!.slot, 'ty');
      expect(st.item('t1')!.history.length, 1); // no new fit, no new date
      // Delete the line: tyre 3 was fitted by mistake, tyre 1 too here.
      await t.tap(find.byTooltip('Delete'));
      await t.pumpAndSettle();
      await t.tap(find.text('Delete').last);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('back-to-spares')));
      await settle(t);
      expect(st.buildOf('m').any((b) => b.id == 'ty'), isFalse);
      final t3 = st.item('t3')!;
      expect(t3.state, 'In stock');
      expect(t3.slot, '');
      expect(
        effectiveEvents(t3.history).where((e) => e.act == 'fitted'),
        isEmpty,
      );
    });

    test(
      'a deleted line leaves its fitted part on the car, on no line',
      () async {
        final (db, st) = await mustangList();
        await col(db, 'inventory').doc('a').set({
          'name': 'Alternator',
          'state': 'Fitted',
          'carId': 'm',
          'slot': 'alt',
        });
        await settleDown();
        st.deleteBuild('m', st.buildOf('m').firstWhere((b) => b.id == 'alt'));
        await settleDown();
        expect(st.item('a')!.slot, '');
        expect(st.item('a')!.state, 'Fitted');
      },
    );

    testWidgets('three identical spare rims link to one line together', (
      t,
    ) async {
      final st = await open(
        t,
        (s) => BuildItemPage(
          car: mustang(s),
          item: s.buildOf('m').firstWhere((b) => b.id == 'sr'),
        ),
        data: () async {
          final r = await mustangList();
          await carDoc(r.$1, 'm').collection('build').doc('sr').set({
            'name': 'Spare rims',
            'system': 'Chassis',
            'place': 'Off the car',
            'fate': 'Keep as spare',
          });
          for (final n in [1, 2, 3]) {
            await col(r.$1, 'inventory').doc('rim$n').set({
              'name': '14" Rim #$n',
              'state': 'In stock',
              'carId': 'm',
              'createdAt': '2026-12-01',
            });
          }
          await settleDown();
          return r;
        },
      );
      final link = find.byKey(const Key('link-spare'));
      await t.scrollUntilVisible(
        link,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      // The part editor is longer since "Where it sits on the map"
      // (v0.50.0): bring the button fully on screen.
      await t.drag(find.byType(Scrollable).first, const Offset(0, -200));
      await t.pumpAndSettle();
      await t.tap(link);
      await t.pumpAndSettle();
      await t.tap(find.textContaining('× 3'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('link-all')));
      await settle(t);
      final line = st.buildOf('m').firstWhere((b) => b.id == 'sr');
      expect(line.items.toSet(), {'rim1', 'rim2', 'rim3'});
      expect(st.item('rim2')!.state, 'In stock');
    });

    Future<(FakeFirebaseFirestore, Store)> offFitData() async {
      final r = await mustangList();
      final b = carDoc(r.$1, 'm').collection('build');
      await b.doc('hl').set({
        'name': 'Headlights LED conversion',
        'system': 'Electrical',
        'place': 'Off the car',
        'fate': 'Waiting to be fitted',
        'items': ['blk'],
      });
      await b.doc('hls').set({
        'name': 'Spare headlights',
        'system': 'Electrical',
        'place': 'Off the car',
        'fate': 'Keep as spare',
        'items': ['chr', 'tyre'],
      });
      for (final (id, name, state) in [
        ('blk', 'LED Headlights Black', 'Fitted'),
        ('chr', 'LED Headlights Chrome', 'Fitted'),
        ('tyre', 'Tyre #3', 'Removed'),
      ]) {
        await col(r.$1, 'inventory').doc(id).set({
          'name': name,
          'state': state,
          'carId': 'm',
          'createdAt': '2026-12-01',
          'history': [
            {'id': 'f$id', 'act': 'fitted', 'date': '2026-12-10', 'car': 'm'},
          ],
        });
      }
      await settleDown();
      return r;
    }

    testWidgets('parts marked fitted on off-car lines: check page fixes', (
      t,
    ) async {
      final st = await open(
        t,
        (s) => TidyPartsPage(car: mustang(s)),
        data: offFitData,
      );
      expect(
        stateMismatches(st.buildOf('m'), st.items).map((m) => m.item.id),
        containsAll(['blk', 'chr', 'tyre']),
      );
      final black = find.byKey(const ValueKey('car-blk'));
      await t.scrollUntilVisible(
        black,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      // The Move bar at the bottom can cover it: press it directly.
      t.widget<ChoiceChip>(black).onSelected!(true);
      await t.pumpAndSettle();
      expect(t.widget<ChoiceChip>(black).selected, isTrue);
      await shot(t, '13-fitted-off-car');
      final fix = find.byKey(const Key('fix-offfit'));
      await t.scrollUntilVisible(
        fix,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      t.widget<FilledButton>(fix).onPressed!();
      await settle(t);
      await settle(t);
      // Black pair: the line is on the car now; the part stays fitted.
      expect(st.buildOf('m').firstWhere((b) => b.id == 'hl').place, 'Fitted');
      expect(st.item('blk')!.state, 'Fitted');
      // Chrome pair: a spare, still on its line, fitting reversed.
      final chr = st.item('chr')!;
      expect(chr.state, 'In stock');
      expect(
        st.buildOf('m').firstWhere((b) => b.id == 'hls').items,
        contains('chr'),
      );
      expect(
        effectiveEvents(chr.history).where((e) => e.act == 'fitted'),
        isEmpty,
      );
      expect(st.item('tyre')!.state, 'In stock');
      expect(stateMismatches(st.buildOf('m'), st.items), isEmpty);
    });

    testWidgets('line page: make a fitted part a spare', (t) async {
      final st = await open(
        t,
        (s) => BuildItemPage(
          car: mustang(s),
          item: s.buildOf('m').firstWhere((b) => b.id == 'hls'),
        ),
        data: offFitData,
      );
      final b = find.byKey(const Key('make-spare-chr'));
      await t.scrollUntilVisible(
        b,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const Key('on-car-chr')), findsOneWidget);
      expect(find.byKey(const Key('on-car-tyre')), findsNothing);
      t.widget<OutlinedButton>(b).onPressed!();
      await settle(t);
      expect(st.item('chr')!.state, 'In stock');
    });
  });

  // Owner 2026-12-17: the 911's engine is at the back, so on the parts map
  // the Engine spot and the Body & exterior spot change places.
  test('rear-engined cars show the engine at the back', () {
    final porsche = Car('p', {
      'make': 'Porsche',
      'model': '911',
      'name': "07' Porsche 911 (997.1) Carrera 4S Cabriolet",
      'generation': '997.1',
    });
    final mustang = Car('m', {'make': 'Ford', 'name': 'Mustang II'});
    expect(rearEngined(porsche), isTrue);
    expect(rearEngined(mustang), isFalse);
    expect(rearEngined(Car('c', {'make': 'Porsche', 'model': 'Cayenne'})),
        isFalse);
    final p = systemSpotsFor(porsche);
    expect(p['Engine'], systemSpots['Body & exterior']);
    expect(p['Body & exterior'], systemSpots['Engine']);
    expect(p['Electrical'], systemSpots['Electrical']);
    expect(systemSpotsFor(mustang), systemSpots);
  });
}
