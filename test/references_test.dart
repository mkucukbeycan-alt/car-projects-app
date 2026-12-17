// References (owner 2026-12-17): renders, internet pictures and web pages
// per car, in Documents as their own group and on the part they are
// tagged to; kept in the library as kind "Reference", never as car photos,
// and marked "not a fact about this car" in the knowledge export.
// With SHOTS=1 this also writes screenshots
// (SHOTS=1 flutter test --update-goldens test/references_test.dart).
import 'package:carprojects/knowledge_export.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/net_photo.dart';
import 'package:carprojects/photos.dart' show mimeFor;
import 'package:carprojects/screens/docs.dart';
import 'package:carprojects/screens/part_record.dart';
import 'package:carprojects/screens/references.dart';
import 'package:carprojects/store.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'parts_first_test.dart' show shots;
import 'parts_first_test.dart' as pf;
import 'stage3_test.dart' show carDoc, col, settleDown, uid;

const _tints = {
  'silver': Color(0xFF8E959D),
  'blue': Color(0xFF2F5D8A),
  'red': Color(0xFF8C1D18),
  'tag': Color(0xFF55524B),
};

Map<String, dynamic> _ref(
  String car,
  String title, {
  String pic = '',
  String link = '',
  String system = '',
  List<String> parts = const [],
}) => {
  'kind': referenceKind,
  'title': title,
  'url': pic.isEmpty ? '' : 'https://store/$pic.jpg',
  'thumb': pic.isEmpty ? '' : 'https://store/$pic-t.jpg',
  'mime': pic.isEmpty ? '' : 'image/jpeg',
  'link': link,
  'cars': [car],
  'system': system,
  'parts': parts,
};

void main() {
  late FakeFirebaseFirestore db;

  Future<Store> open(WidgetTester t, Widget Function(Store) page) async {
    if (shots) await t.runAsync(pf.loadFonts);
    t.view.physicalSize = const Size(1236, 2700);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    NetPhoto.debugBuilder = (url, fit) {
      final k = _tints.keys.where(url.contains).firstOrNull;
      return ColoredBox(
        color: _tints[k] ?? Colors.grey,
        child: Center(
          child: Icon(
            k == 'tag' ? Icons.settings : Icons.directions_car,
            color: Colors.white38,
            size: 54,
          ),
        ),
      );
    };
    addTearDown(() => NetPhoto.debugBuilder = null);
    late Store st;
    await t.runAsync(() async {
      db = FakeFirebaseFirestore();
      await carDoc(db, 'p').set({'name': 'Porsche 997.1', 'ord': 1});
      await carDoc(db, 'm').set({'name': 'Ford Mustang II', 'ord': 2});
      await carDoc(db, 'm').collection('build').doc('top').set({
        'unit': 'Gearbox',
        'name': '3-speed Toploader gearbox',
        'system': 'Transmission',
        'place': 'Fitted',
      });
      await carDoc(db, 'm').collection('build').doc('c4').set({
        'unit': 'Gearbox',
        'name': 'C4 automatic',
        'system': 'Transmission',
        'place': 'Fitted',
      });
      final lib = col(db, 'library');
      await lib.doc('wm').set({
        'kind': 'Workshop manual',
        'title': '997 Workshop manual vol. 2',
        'url': 'https://store/wm.pdf',
        'mime': 'application/pdf',
        'cars': ['p'],
      });
      await lib
          .doc('r1')
          .set(
            _ref(
              'p',
              'GT Silver, black wheels',
              pic: 'silver',
              system: 'Body & exterior',
            ),
          );
      await lib
          .doc('r2')
          .set(
            _ref(
              'p',
              'Cobalt blue, silver wheels',
              pic: 'blue',
              system: 'Body & exterior',
            ),
          );
      // Three angles of one render, saved at once: one group.
      for (final k in ['b', 'c']) {
        await lib
            .doc('r2$k')
            .set(
              _ref(
                'p',
                'Cobalt blue, silver wheels',
                pic: 'blue$k',
                system: 'Body & exterior',
              ),
            );
      }
      await lib
          .doc('r3')
          .set(
            _ref(
              'p',
              'Guards red: too loud',
              pic: 'red',
              system: 'Body & exterior',
            ),
          );
      await lib
          .doc('r4')
          .set(
            _ref(
              'p',
              'Paint code chart, 997',
              link: 'https://www.colour-site.com/997',
              system: 'Body & exterior',
            ),
          );
      await lib.doc('r5').set({
        ..._ref(
          'p',
          'Colour and trim brochure 2007',
          system: 'Body & exterior',
        ),
        'url': 'https://store/brochure.pdf',
        'mime': 'application/pdf',
        'fileName': 'brochure-2007.pdf',
      });
      await lib.doc('m4').set({
        ..._ref(
          'm',
          'Toploader bellhousing drawing',
          system: 'Transmission',
          parts: ['top'],
        ),
        'url': 'https://store/files/bellhousing.dwg',
        'mime': 'application/acad',
        'fileName': 'bellhousing.dwg',
      });
      await lib.doc('m5').set({
        ..._ref(
          'm',
          'Toploader bellhousing drawing',
          system: 'Transmission',
          parts: ['top'],
        ),
        'url': 'https://store/files/bellhousing.dxf',
        'mime': 'application/dxf',
        'fileName': 'bellhousing.dxf',
      });
      await lib
          .doc('m1')
          .set(
            _ref(
              'm',
              'Toploader tag, where it sits',
              pic: 'tag',
              system: 'Transmission',
              parts: ['top'],
            ),
          );
      await lib
          .doc('m2')
          .set(
            _ref(
              'm',
              'How to read the Toploader tag',
              link: 'parts-site.com/toploader-id',
              system: 'Transmission',
              parts: ['top'],
            ),
          );
      await lib
          .doc('m3')
          .set(
            _ref(
              'm',
              'C4 pan shape vs C3',
              link: 'https://forum-site.com/c4-pan',
              system: 'Transmission',
              parts: ['c4'],
            ),
          );
      await col(db, 'garageSettings').doc('main').set({'showAll': false});
      st = Store(uid, db: db)
        ..syncWait = const Duration(milliseconds: 300)
        ..serverGet = (q) => q.get();
      st.start();
      await settleDown();
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await t.pumpWidget(
      StoreScope(
        store: st,
        child: MaterialApp(
          theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
          home: page(st),
        ),
      ),
    );
    await t.pumpAndSettle();
    return st;
  }

  Future<void> shot(WidgetTester t, String name) async {
    if (!shots) return;
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/references/$name.png'),
    );
  }

  test('a reference is its own kind, a document group of its own', () {
    expect(allDocKinds, contains(referenceKind));
    expect(docGroups.map((g) => g.$1), contains('References'));
    final l = LibraryItem('x', _ref('p', 'Render', pic: 'a'));
    expect(l.isReference, isTrue);
    expect(LibraryItem('y', {'kind': 'Workshop manual'}).isReference, isFalse);
    expect(linkHost('https://www.colour-site.com/997'), 'colour-site.com');
    expect(linkHost('parts-site.com/x'), 'parts-site.com');
    // Any file kind can be a reference; only pictures show in the app.
    final dwg = LibraryItem('d', {
      ..._ref('m', 'Drawing'),
      'url': 'https://store/x.dwg',
      'mime': mimeFor('bellhousing.DWG'),
      'fileName': 'bellhousing.DWG',
    });
    expect(dwg.isPicture, isFalse);
    expect(fileKind(dwg), 'DWG file');
    expect(mimeFor('a.pdf'), 'application/pdf');
    expect(mimeFor('a.xyz'), 'application/octet-stream');
    expect(mimeFor('a.dwg').startsWith('image/'), isFalse);
    expect(LibraryItem('p', _ref('p', 'Render', pic: 'a')).isPicture, isTrue);
  });

  testWidgets('Documents: References group, pictures then links', (t) async {
    await open(t, (_) => const DocsPage(carId: 'p'));
    expect(find.text('REFERENCES'), findsOneWidget);
    expect(find.text('GT Silver, black wheels'), findsOneWidget);
    // Same name: one card with a count.
    expect(find.text('Cobalt blue, silver wheels'), findsOneWidget);
    expect(find.text('3 pictures'), findsOneWidget);
    expect(find.text('Paint code chart, 997'), findsOneWidget);
    expect(find.text('colour-site.com'), findsOneWidget);
    expect(find.text('Colour and trim brochure 2007'), findsOneWidget);
    expect(find.text('PDF'), findsOneWidget);
    // The manual stays under Technical; the Mustang's references are not here.
    expect(find.text('997 Workshop manual vol. 2'), findsOneWidget);
    expect(find.text('Toploader tag, where it sits'), findsNothing);
    // Pictures come before links.
    expect(
      t.getTopLeft(find.text('GT Silver, black wheels')).dy <
          t.getTopLeft(find.text('Paint code chart, 997')).dy,
      isTrue,
    );
    await shot(t, '1-documents-porsche');
  });

  testWidgets('Search finds references by their part', (t) async {
    await open(t, (_) => const DocsPage(carId: 'm'));
    expect(find.text('C4 pan shape vs C3'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'toploader');
    await t.pumpAndSettle();
    expect(find.text('Toploader tag, where it sits'), findsOneWidget);
    expect(find.text('How to read the Toploader tag'), findsOneWidget);
    expect(find.text('C4 pan shape vs C3'), findsNothing);
    await shot(t, '2-search-mustang');
  });

  testWidgets('the part page lists its references apart', (t) async {
    await open(t, (st) => PartRecordPage(car: st.car('m')!, itemId: 'top'));
    await t.scrollUntilVisible(
      find.byKey(const ValueKey('ref-add')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    expect(
      find.text('References (4) · not photos of this car'),
      findsOneWidget,
    );
    expect(find.text('Toploader bellhousing drawing'), findsOneWidget);
    // The DWG and the DXF share a name: one line, opening to both.
    expect(find.text('2 files'), findsOneWidget);
    expect(find.text('DWG file'), findsNothing);
    expect(find.text('Toploader tag, where it sits'), findsOneWidget);
    expect(find.text('How to read the Toploader tag'), findsOneWidget);
    expect(find.text('C4 pan shape vs C3'), findsNothing);
    expect(find.text('Add a reference for this part'), findsOneWidget);
    await shot(t, '3-part-page');
  });

  testWidgets('a group opens to all of it, and takes more', (t) async {
    await open(t, (_) => const DocsPage(carId: 'p'));
    await t.tap(
      find.byKey(const ValueKey('ref-group-cobalt blue, silver wheels')),
    );
    await t.pumpAndSettle();
    expect(
      find.text('3 pictures · reference, not photos of Porsche 997.1'),
      findsOneWidget,
    );
    expect(find.byType(ReferenceCard), findsNWidgets(3));
    expect(find.text('Add more to this group'), findsOneWidget);
    await shot(t, '7-group-page');
    await t.tap(find.text('Add more to this group'));
    await t.pumpAndSettle();
    // Same name and system to start with.
    expect(find.text('Cobalt blue, silver wheels'), findsOneWidget);
    final sys = t.widget<ChoiceChip>(
      find.widgetWithText(ChoiceChip, 'Body & exterior'),
    );
    expect(sys.selected, isTrue);
  });

  test('groups: same name together, unnamed alone, pictures first', () {
    LibraryItem r(String id, String title, {bool pic = true}) => LibraryItem(
      id,
      _ref('p', title, pic: pic ? id : '', link: pic ? '' : 'x.com'),
    );
    final g = referenceGroups([
      r('a', 'Blue'),
      r('b', ''),
      r('c', 'blue ', pic: false),
      r('d', ''),
      r('e', 'Blue'),
    ]);
    expect(g.map((x) => x.map((l) => l.id).join()).toList(), ['aec', 'b', 'd']);
  });

  testWidgets('adding a link tagged to a part', (t) async {
    final st = await open(t, (st) => ReferenceEditor(car: st.car('m')!));
    await t.tap(find.text('Link'));
    await t.pumpAndSettle();
    final fields = find.byType(TextField);
    await t.enterText(fields.at(0), 'https://www.fordparts.example/c4');
    await t.enterText(fields.at(1), 'C4 band adjustment');
    await t.tap(find.byKey(const ValueKey('ref-part')));
    await t.pumpAndSettle();
    await t.tap(find.text('C4 automatic'));
    await t.pumpAndSettle();
    expect(find.text('Part: C4 automatic'), findsOneWidget);
    await shot(t, '4-add-link');
    await t.tap(find.byKey(const ValueKey('ref-save')));
    await t.runAsync(settleDown);
    await t.pumpAndSettle();
    final added = st.library.where((l) => l.title == 'C4 band adjustment');
    expect(added, hasLength(1));
    final l = added.single;
    expect(l.kind, referenceKind);
    expect(l.cars, ['m']);
    expect(l.parts, ['c4']);
    // Picking the part filled in its system.
    expect(l.system, 'Transmission');
    expect(l.link, 'https://www.fordparts.example/c4');
    expect(l.hasFile, isFalse);
    // Never a car photo.
    expect(st.photosOf('m'), isEmpty);
  });

  testWidgets('a file reference: any kind, up to 25 MB', (t) async {
    await open(t, (st) => ReferenceEditor(car: st.car('m')!));
    await t.tap(find.text('File'));
    await t.pumpAndSettle();
    expect(find.text('Choose a file (PDF, DWG…)'), findsOneWidget);
    expect(
      find.textContaining('DWG drawing or any other file'),
      findsOneWidget,
    );
    await t.tap(find.byKey(const ValueKey('ref-save')));
    await t.pumpAndSettle();
    expect(find.text('Choose the file first.'), findsOneWidget);
    await shot(t, '5-add-file');
  });

  test('the knowledge export marks references as not facts', () {
    final e = carExport(
      carId: 'm',
      records: [
        ExportRecord('library', 'm2xxxxxxxxxxxx', _ref('m', 'Tag how-to')),
        ExportRecord('library', 'wmxxxxxxxxxxxx', {
          'kind': 'Workshop manual',
          'title': 'Shop manual',
          'cars': ['m'],
        }),
      ],
      carIds: const ['m'],
      exportedAt: '2026-12-17',
      appVersion: 'test',
    );
    final recs = (e['records'] as List).cast<Map<String, Object?>>();
    final ref = recs.firstWhere((r) => r['title'] == 'Tag how-to');
    final man = recs.firstWhere((r) => r['title'] == 'Shop manual');
    expect(ref['type'], 'Reference (not a fact about this car)');
    expect(ref['caution'], referenceCaution);
    expect(man['type'], 'Library document');
    expect(man.containsKey('caution'), isFalse);
    expect(
      carExportText(e),
      contains('**Reference, not a fact about this car'),
    );
  });
}
