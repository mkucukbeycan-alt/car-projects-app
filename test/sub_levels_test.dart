// Sub-levels of the parts map (owner 2026-12-18): "I am now actually using
// blank parts as sub-levels". Lines such as Lighting, Cooling system and
// Seats held parts but showed a part status ("Bought, waiting to fit").
// They can now be sub-levels: folders with no status, added, renamed,
// moved and deleted like the main groups. Real parts that hold parts (the
// front header panel, the taillight housings with a spare linked, the V6)
// stay parts. The Mustang lines below are from the owner's 18 Dec
// knowledge export. Screens: SHOTS=1 flutter test
// test/sub_levels_test.dart --update-goldens.

import 'package:carprojects/models.dart';
import 'package:carprojects/screens/build_sheet.dart' show BuildItemPage;
import 'package:carprojects/screens/parts_map.dart';
import 'package:carprojects/screens/part_record.dart';
import 'package:carprojects/screens/sub_levels_page.dart';
import 'package:carprojects/store.dart';
import 'package:carprojects/sub_levels.dart';
import 'package:carprojects/tidy_parts.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show SetOptions;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'parts_first_test.dart' show loadFonts, shots, tapIn;
import 'stage3_test.dart' show carDoc, col, garage, settleDown;

const _wait = {'place': 'Off the car', 'fate': 'Waiting to be fitted'};
const _spare = {'place': 'Off the car', 'fate': 'Keep as spare'};
const _on = {'place': 'Fitted'};

/// The Mustang ('m') with part of its 18 Dec parts list: folder lines
/// stored as blank parts, and real parts that hold parts.
Future<(FakeFirebaseFirestore, Store)> mustangFolders() async {
  final (db, st) = await garage();
  await carDoc(
    db,
    'm',
  ).set({'name': "74' Ford Mustang II", 'year': 1974}, SetOptions(merge: true));
  final b = carDoc(db, 'm').collection('build');
  var ord = 0;
  for (final (id, on, sys, m)
      in <(String, String, String, Map<String, dynamic>)>[
        // Electrical
        ('ign', '', 'Electrical', {'name': 'Ignition system', ..._wait}),
        (
          'box',
          'ign',
          'Electrical',
          {'name': 'Ignition control box', 'number': '6425', ..._wait},
        ),
        (
          'coil',
          'ign',
          'Electrical',
          {'name': 'Ignition coil', 'number': '8202', ..._wait},
        ),
        ('light', '', 'Electrical', {'name': 'Lighting', ..._wait}),
        ('tail', 'light', 'Electrical', {'name': 'Taillights', ..._wait}),
        (
          'house',
          'tail',
          'Electrical',
          {
            'name': 'Taillight housings',
            'note': 'Better-condition used replacement housings',
            ..._wait,
          },
        ),
        (
          'led',
          'house',
          'Electrical',
          {
            'name': 'Rear lighting LED conversion kit',
            'number': 'CRH114 / CRH115',
            ..._wait,
          },
        ),
        ('lens', 'house', 'Electrical', {'name': 'Taillight lenses', ..._on}),
        (
          'gask',
          'house',
          'Electrical',
          {'name': 'Taillight gaskets', 'number': 'A4400116', ..._on},
        ),
        ('side', 'light', 'Electrical', {'name': 'Side markers', ..._wait}),
        for (final p in ['front LH', 'front RH', 'rear LH', 'rear RH'])
          (
            'sm${p.replaceAll(' ', '')}',
            'side',
            'Electrical',
            {'name': 'Side marker $p', ..._wait},
          ),
        ('head', 'light', 'Electrical', {'name': 'Headlights', ..._wait}),
        (
          'hled',
          'head',
          'Electrical',
          {'name': 'Headlights LED conversion', ..._wait},
        ),
        (
          'sph',
          'light',
          'Electrical',
          {'name': 'Spare headlights (for LED conversion)', ..._wait},
        ),
        (
          'plate',
          'light',
          'Electrical',
          {'name': 'Rear license plate light assembly', ..._wait},
        ),
        (
          'start',
          '',
          'Electrical',
          {'name': 'Starting & charging system', ..._wait},
        ),
        (
          'relay',
          'start',
          'Electrical',
          {'name': 'Starter relay', 'number': '7311', ..._wait},
        ),
        (
          'relay2',
          'start',
          'Electrical',
          {'name': 'Spare starter relay', 'number': 'B6AZ-11450-A', ..._spare},
        ),
        (
          'batt',
          'start',
          'Electrical',
          {'name': 'Battery', 'number': 'F17', ..._wait},
        ),
        (
          'wiring',
          '',
          'Electrical',
          {'name': 'Main wiring and circuit protection', ..._on},
        ),
        (
          'dash',
          'wiring',
          'Electrical',
          {'name': 'Under-dash main harness and fuse box', ..._on},
        ),
        (
          'bayh',
          'wiring',
          'Electrical',
          {'name': 'Engine bay harness', 'place': 'Planned'},
        ),
        (
          'rearh',
          'wiring',
          'Electrical',
          {'name': 'Rear body and taillight harness', ..._on},
        ),
        // Body: the header panel is a real panel with parts on it.
        (
          'panels',
          '',
          'Body & exterior',
          {'name': 'Body and body panels', ..._on},
        ),
        (
          'header',
          'panels',
          'Body & exterior',
          {'name': 'Front header panel', ..._on},
        ),
        (
          'grille',
          'header',
          'Body & exterior',
          {'name': 'Front grilles with Fog lights', ..._on},
        ),
        (
          'bezel',
          'header',
          'Body & exterior',
          {'name': 'Headlight bezels, chrome', ..._on},
        ),
        ('hood', 'panels', 'Body & exterior', {'name': 'Hood', ..._on}),
        // Engine
        ('v6', '', 'Engine', {'name': 'V6 Engine assembly', ..._on}),
        (
          'im',
          'v6',
          'Engine',
          {'name': 'Ford V6 intake manifold', 'number': '75TF-9425-AA', ..._on},
        ),
        ('cool', '', 'Engine', {'name': 'Cooling system', ..._wait}),
        ('rad', 'cool', 'Engine', {'name': 'Radiator', ..._spare}),
        (
          'tank',
          'cool',
          'Engine',
          {'name': 'Radiator overflow tank', 'place': 'Planned'},
        ),
        ('exh', '', 'Engine', {'name': 'Exhaust system', ..._wait}),
        // Interior
        ('seats', '', 'Interior', {'name': 'Seats', ..._on}),
        ('carpet', '', 'Interior', {'name': 'Carpet', ..._on}),
        ('dashb', '', 'Interior', {'name': 'Dashboard', ..._on}),
        (
          'clus',
          'dashb',
          'Interior',
          {'name': 'Instrument/gauge cluster', ..._wait},
        ),
      ]) {
    await b.doc(id).set({...m, 'system': sys, 'on': on, 'ord': ++ord});
  }
  // The used housings are a spare linked to their line.
  await col(db, 'inventory').doc('hs').set({
    'name': 'Taillight housings (used)',
    'state': 'In stock',
    'carId': 'm',
    'slot': 'house',
  });
  // 23 photos of the engine bay area in the export; two are enough here.
  for (final p in ['p1', 'p2']) {
    await carDoc(db, 'm').collection('photos').doc(p).set({
      'url': 'https://example.com/$p.jpg',
      'items': ['light'],
      'tarih': '2026-12-01',
    });
  }
  await settleDown();
  return (db, st);
}

/// The lines the convert page ticks for the Mustang above.
const _likely = {
  'ign',
  'light',
  'tail',
  'side',
  'head',
  'start',
  'wiring',
  'panels',
  'cool',
  'exh',
  'seats',
  'carpet',
};

Future<void> _settle([WidgetTester? t]) async {
  if (t == null) return settleDown();
  await t.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await settleDown();
  });
  await t.pumpAndSettle();
}

void main() {
  group('rules', () {
    test(
      'folder lines are ticked; real parts that hold parts are not',
      () async {
        final (_, st) = await mustangFolders();
        final s = folderSuggestions(st.buildOf('m'), st.items);
        final likely = {
          for (final x in s)
            if (x.likely) x.line.id,
        };
        expect(likely, _likely);
        final rest = {
          for (final x in s)
            if (!x.likely) x.line.id: x.why,
        };
        // Front header panel, taillight housings (spare linked), the V6,
        // the dashboard: offered, unticked.
        expect(rest.keys.toSet(), {'header', 'house', 'v6', 'dashb'});
        expect(rest['house'], contains('spare linked'));
        expect(rest['v6'], contains('an engine'));
        // Hood, a part with nothing on it, is not offered at all.
        expect(s.any((x) => x.line.id == 'hood'), isFalse);
      },
    );

    test('ticked lines become sub-levels: no status, not counted, '
        'contents kept', () async {
      final (_, st) = await mustangFolders();
      final before = st.buildOf('m').where((b) => b.isPart).length;
      await st.setSubLevel('m', [
        for (final b in st.buildOf('m'))
          if (_likely.contains(b.id)) b,
      ], group: true);
      await settleDown();
      final lines = st.buildOf('m');
      final groups = st.subLevelsOf('m');
      expect(groups.map((g) => g.id).toSet(), _likely);
      // Out of the parts list, counts and checks.
      expect(lines.any((b) => _likely.contains(b.id)), isFalse);
      expect(lines.where((b) => b.isPart).length, before - _likely.length);
      expect(st.buildAllOf('m').length, lines.length + _likely.length);
      for (final g in groups) {
        expect(g.isPart, isFalse);
        expect(g.isAbsent, isFalse);
      }
      // What is in them stays in them.
      final light = groups.firstWhere((g) => g.id == 'light');
      final inLight = partsInFolder('light', lines, groups);
      expect(inLight.length, 11);
      expect(folderSummary(inLight), '11 parts · 2 on the car · 9 waiting');
      expect(
        folderSummary(partsInFolder('start', lines, groups)),
        '3 parts · 2 waiting · 1 spare',
      );
      expect(folderSummary(partsInFolder('exh', lines, groups)), 'Empty');
      expect(
        folderLabel(groups.firstWhere((g) => g.id == 'tail'), groups),
        'Electrical › Lighting › Taillights',
      );
      // The housing is still a real part with its status, lenses on it.
      final house = lines.firstWhere((b) => b.id == 'house');
      expect(house.status, 'Bought, waiting to fit');
      expect(linesOn('house', lines).length, 3);
      expect(folderOf(house, groups)!.id, 'tail');
      // The map: nothing in a folder is listed loose in its group.
      final map = {
        for (final g in groupForMap(
          lines,
          inFolders: {for (final g in groups) g.id},
        ))
          g.system: g,
      };
      expect(map['Electrical'], isNull);
      expect(map['Engine']!.units.map((u) => u.id), ['v6']);
      expect(map['Engine']!.loose, isEmpty);
      expect(map['Interior']!.units.map((b) => b.id), ['dashb']);
      final c = contentsOf('light', lines, groups);
      expect(c.folders.map((g) => g.id), ['tail', 'side', 'head']);
      expect(c.loose.map((b) => b.id), ['sph', 'plate']);
      // Photos tagged to Lighting stay with it.
      expect(st.photosOfItem('m', light.id).length, 2);
      // Tidy checks no longer see the folders as parts.
      expect(
        doubleCounts(lines)
            .any((d) => d.lines.any((b) => _likely.contains(b.id))),
        isFalse,
      );
      // Nothing left to suggest.
      expect(
        folderSuggestions(lines, st.items).where((s) => s.likely),
        isEmpty,
      );
    });

    test('add, rename, move, delete a sub-level; a part goes back to being '
        'a part with its old status', () async {
      final (_, st) = await mustangFolders();
      await st.setSubLevel('m', [
        for (final b in st.buildOf('m'))
          if (_likely.contains(b.id)) b,
      ], group: true);
      await settleDown();
      // Add "Front seats" inside Seats, file a new part in it.
      final id = st.addSubLevel(
        'm',
        'Front seats',
        'Interior',
        inside: 'seats',
        note: 'Buckets',
      );
      await settleDown();
      var g = st.subLevelsOf('m').firstWhere((x) => x.id == id);
      expect(g.on, 'seats');
      expect(g.note, 'Buckets');
      final hood = st.buildOf('m').firstWhere((b) => b.id == 'hood');
      st.setBuildOn('m', hood, id);
      await settleDown();
      final moved = st.buildOf('m').firstWhere((b) => b.id == 'hood');
      expect(moved.on, id);
      expect(moved.system, 'Interior');
      expect(moved.status, 'On the car');
      // Rename.
      st.editSubLevel('m', g, 'Front bucket seats', 'Recaro');
      await settleDown();
      g = st.subLevelsOf('m').firstWhere((x) => x.id == id);
      expect(g.name, 'Front bucket seats');
      // Move Cooling system to Body & exterior: its parts go along.
      final cool = st.subLevelsOf('m').firstWhere((x) => x.id == 'cool');
      st.moveSubLevel('m', cool, 'Body & exterior', 'panels');
      await settleDown();
      expect(
        st.subLevelsOf('m').firstWhere((x) => x.id == 'cool').on,
        'panels',
      );
      expect(
        st.buildOf('m').firstWhere((b) => b.id == 'rad').system,
        'Body & exterior',
      );
      // A folder cannot move inside itself.
      final light = st.subLevelsOf('m').firstWhere((x) => x.id == 'light');
      expect(
        moveTargets(light, st.subLevelsOf('m')).map((x) => x.id),
        isNot(anyOf(contains('tail'), contains('light'))),
      );
      // Delete Side markers: its 4 parts move up into Lighting.
      final side = st.subLevelsOf('m').firstWhere((x) => x.id == 'side');
      await st.deleteSubLevel('m', side);
      await settleDown();
      expect(st.subLevelsOf('m').any((x) => x.id == 'side'), isFalse);
      final ups = st
          .buildOf('m')
          .where((b) => b.name.startsWith('Side marker'));
      expect(ups.length, 4);
      expect(ups.every((b) => b.on == 'light'), isTrue);
      // Delete a parent with a sub-level in it: the sub-level moves up.
      final seats = st.subLevelsOf('m').firstWhere((x) => x.id == 'seats');
      await st.deleteSubLevel('m', seats);
      await settleDown();
      expect(st.subLevelsOf('m').firstWhere((x) => x.id == id).on, '');
      // Cooling system back to a part: its old status returns.
      await st.setSubLevel('m', [
        st.subLevelsOf('m').firstWhere((x) => x.id == 'cool'),
      ], group: false);
      await settleDown();
      final back = st.buildOf('m').firstWhere((b) => b.id == 'cool');
      expect(back.status, 'Bought, waiting to fit');
      // Deleting a part in a folder leaves what was on it in the folder.
      final house = st.buildOf('m').firstWhere((b) => b.id == 'house');
      st.deleteBuild('m', house);
      await settleDown();
      expect(st.buildOf('m').firstWhere((b) => b.id == 'lens').on, 'tail');
    });

    test('lines left unticked once are not suggested again', () async {
      final (_, st) = await mustangFolders();
      final s = folderSuggestions(
        st.buildOf('m'),
        st.items,
        kept: {'folder:exh', 'folder:cool'},
      );
      final likely = {
        for (final x in s)
          if (x.likely) x.line.id,
      };
      expect(likely, _likely.difference({'exh', 'cool'}));
    });
  });

  group('screens', () {
    Future<Store> open(
      WidgetTester t,
      Widget Function(Store) page, {
      bool folders = true,
      double height = 2700,
    }) async {
      if (shots) await t.runAsync(loadFonts);
      t.view.physicalSize = Size(1236, height);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      late Store st;
      await t.runAsync(() async {
        final (_, s) = await mustangFolders();
        st = s;
        if (folders) {
          await st.setSubLevel('m', [
            for (final b in st.buildOf('m'))
              if (_likely.contains(b.id)) b,
          ], group: true);
          await settleDown();
        }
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
        matchesGoldenFile('shots/sub_levels/$name.png'),
      );
    }

    Car mustang(Store st) => st.car('m')!;

    Future<void> seek(WidgetTester t, Finder f) async {
      await t.scrollUntilVisible(
        f,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
    }

    Future<void> openElectrical(WidgetTester t) async {
      // Close Engine, open Electrical.
      await tapIn(t, find.text('Engine').last);
      await t.pumpAndSettle();
      await tapIn(t, find.text('Electrical').last);
      await t.pumpAndSettle();
    }

    testWidgets('convert page: ticked folders become sub-levels', (t) async {
      final st = await open(
        t,
        (s) => SubLevelsPage(car: mustang(s)),
        folders: false,
        height: 4200,
      );
      expect(find.text('LOOK LIKE FOLDERS · 12 TICKED'), findsOneWidget);
      await shot(t, '7-convert-once');
      // Leave Exhaust system a part.
      await seek(t, find.byKey(const ValueKey('fold-exh')));
      await t.tap(find.byKey(const ValueKey('fold-exh')));
      await t.pumpAndSettle();
      await seek(
        t,
        find.text('HOLD PARTS BUT LOOK LIKE REAL PARTS · LEFT UNTICKED'),
      );
      await seek(t, find.byKey(const Key('make-sub-levels')));
      await t.tap(find.byKey(const Key('make-sub-levels')));
      await _settle(t);
      expect(st.subLevelsOf('m').length, 11);
      expect(st.buildOf('m').any((b) => b.id == 'exh'), isTrue);
      // Exhaust is remembered as a part: no longer counted as a suggestion.
      expect(folderSuggestionCount(st, mustang(st)), 0);
    });

    testWidgets('parts map: today, blank parts show a status', (t) async {
      await open(t, (s) => PartsMapPage(car: mustang(s)), folders: false);
      expect(find.byKey(const Key('folders-to-check')), findsOneWidget);
      await openElectrical(t);
      for (final id in ['ign', 'light']) {
        expect(find.byKey(ValueKey('edit-$id')), findsOneWidget);
      }
      await shot(t, '1-today');
    });

    testWidgets('parts map: gold folders, open, menu, delete', (t) async {
      final st = await open(t, (s) => PartsMapPage(car: mustang(s)));
      expect(find.byKey(const Key('folders-to-check')), findsNothing);
      await openElectrical(t);
      expect(find.text('Lighting'), findsOneWidget);
      expect(find.text('11 parts · 2 on the car · 9 waiting'), findsOneWidget);
      await tapIn(t, find.text('Lighting'));
      await t.pumpAndSettle();
      await tapIn(t, find.text('Taillights'));
      await t.pumpAndSettle();
      // The housing is a part: a status and a pencil; its lenses on it.
      expect(find.byKey(const ValueKey('edit-house')), findsOneWidget);
      expect(find.textContaining('Bought, waiting to fit · '), findsWidgets);
      await t.drag(find.byType(Scrollable).first, const Offset(0, -500));
      await t.pumpAndSettle();
      await shot(t, '2-with-sub-levels');
      // Menu of Side markers.
      await tapIn(t, find.byKey(const ValueKey('folder-menu-side')));
      await t.pumpAndSettle();
      expect(find.text('Rename or add a note'), findsOneWidget);
      expect(find.text('Delete sub-level'), findsOneWidget);
      await shot(t, '3-sub-level-menu');
      await t.tap(find.byKey(const ValueKey('menu-delete')));
      await t.pumpAndSettle();
      expect(find.text('Delete "Side markers"?'), findsOneWidget);
      expect(find.textContaining('moves up into Lighting'), findsOneWidget);
      await shot(t, '4-delete');
      await t.tap(find.text('Delete sub-level'));
      await _settle(t);
      expect(st.subLevelsOf('m').any((g) => g.id == 'side'), isFalse);
      expect(
        st.buildOf('m').where((b) => b.on == 'light').length,
        6, // the 4 side markers moved up, spare headlights, plate light
      );
    });

    testWidgets('add a sub-level to a main group', (t) async {
      final st = await open(t, (s) => PartsMapPage(car: mustang(s)));
      await tapIn(t, find.text('Engine').last);
      await t.pumpAndSettle();
      await tapIn(t, find.text('Interior').last);
      await t.pumpAndSettle();
      await tapIn(t, find.byKey(const ValueKey('add-folder-to-Interior')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('sub-level-name')), 'Door panels');
      await t.pumpAndSettle();
      await shot(t, '5-add-sub-level');
      await t.tap(find.byKey(const Key('sub-level-ok')));
      await _settle(t);
      final g = st.subLevelsOf('m').firstWhere((x) => x.name == 'Door panels');
      expect(g.system, 'Interior');
      expect(g.on, '');
      expect(find.text('Door panels'), findsOneWidget);
      // The dialog's fields are disposed a second after it closes.
      await t.pump(const Duration(seconds: 2));
    });

    testWidgets('part editor: where it sits on the map', (t) async {
      final st = await open(
        t,
        (s) => BuildItemPage(
          car: mustang(s),
          item: s.buildOf('m').firstWhere((b) => b.id == 'plate'),
        ),
      );
      await seek(t, find.text('Electrical › Lighting'));
      await seek(t, find.byKey(const Key('where-on-map')));
      await t.tap(find.byKey(const Key('where-on-map')));
      await t.pumpAndSettle();
      expect(find.text('Electrical (no sub-level)'), findsOneWidget);
      expect(find.text('Taillights'), findsOneWidget);
      await shot(t, '6-part-editor');
      await t.tap(find.byKey(const ValueKey('folder-tail')));
      await t.pumpAndSettle();
      expect(find.text('Electrical › Lighting › Taillights'), findsOneWidget);
      await seek(t, find.text('Save'));
      await t.tap(find.text('Save').first);
      await _settle(t);
      expect(st.buildOf('m').firstWhere((b) => b.id == 'plate').on, 'tail');
    });

    testWidgets('part page says which sub-level it sits in', (t) async {
      await open(t, (s) => PartRecordPage(car: mustang(s), itemId: 'lens'));
      await seek(t, find.text('Electrical › Lighting › Taillights'));
      expect(find.text('Taillight housings'), findsWidgets);
    });
  });
}
