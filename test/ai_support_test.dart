// AI support step 1 (owner 2026-12-17, "Build step 1 now"): the text
// copied into any AI, reading its CONCLUSION block back, and saving each
// line only when the owner taps Save. With SHOTS=1 this also writes
// screenshots (flutter test --update-goldens test/ai_support_test.dart).
import 'dart:io';

import 'package:image/image.dart' as im;
import 'package:carprojects/ai_brief.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/photo_edit.dart' show aiPhotoCopy;
import 'package:carprojects/screens/ask_ai.dart';
import 'package:carprojects/screens/notebook.dart' show NotebookTab, NoteEditor;
import 'package:carprojects/net_photo.dart';
import 'package:carprojects/store.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'parts_first_test.dart' show shots;
import 'parts_first_test.dart' as pf;
import 'stage3_test.dart' show carDoc, col, settleDown;

/// The made-up garage, for the assistant's tests too.
Future<(FakeFirebaseFirestore, Store)> aiGarage() => _garage();
Future<Store> aiUi(WidgetTester t) => _ui(t);
Future<void> aiOpen(WidgetTester t, Store st, Widget page) =>
    _open(t, st, page);

Future<(FakeFirebaseFirestore, Store)> _garage() async {
  final db = FakeFirebaseFirestore();
  final p = carDoc(db, 'p');
  await p.set({
    'name': 'Porsche 997.1',
    'make': 'Porsche',
    'model': '911 Carrera 4S Cabriolet',
    'generation': '997.1',
    'year': 2007,
    'km': 95000,
    'kmTarih': '2026-07-09',
    'currency': 'EUR',
    'ord': 1,
    'aiFacts':
        'Converted to rear-wheel drive (front drive removed)\n'
        'Spacers: genuine Porsche 5 mm front and rear',
    'spec': [
      {'key': 'Colour', 'factory': 'Black', 'now': 'BRC metallic'},
      {'key': 'Gearbox', 'factory': 'Tiptronic', 'now': ''},
    ],
  });
  final build = p.collection('build');
  await build.doc('aos').set({
    'unit': 'Engine',
    'name': 'Air-oil separator',
    'place': 'Fitted',
    'maker': 'Original',
    'system': 'Engine',
    'confidence': 'Confirmed',
  });
  await build.doc('pump').set({
    'unit': 'Engine',
    'name': 'Water pump',
    'place': 'Fitted',
    'system': 'Engine',
    'confidence': 'Hypothesis',
  });
  await build.doc('trim').set({
    'unit': 'Body',
    'name': 'Door trim',
    'place': 'Fitted',
    'system': 'Interior',
    'confidence': 'Confirmed',
  });
  await col(db, 'inventory').doc('kayser').set({
    'name': 'Kayser AOS',
    'partNo': '997.107.023',
    'carId': 'p',
    'state': 'In stock',
    'location': 'Garage shelf B',
    'unitCost': 210.0,
    'pb': 'EUR',
  });
  await p.collection('jobs').doc('svc').set({
    'tarih': '2025-02-27',
    'title': 'Oil service',
    'type': 'maintenance',
    'lines': [
      {'item': 'Engine oil 8.5 l', 'tutar': 4321.0, 'pb': 'TL'},
      {'item': 'Oil filter', 'tutar': 987.0, 'pb': 'TL'},
    ],
  });
  await p.collection('wish').doc('aos').set({
    'title': 'Air-oil separator job',
    'status': 'Planned',
    'must': true,
    'parts': 'AOS, hoses',
  });
  final notes = p.collection('notes');
  await notes.doc('d1').set({
    'kind': 'Decision',
    'tarih': '2026-11-03',
    'title': 'AOS at the spring 2027 service',
    'status': 'Settled',
    'system': 'Engine',
    'from': 'ChatGPT',
  });
  await notes.doc('q1').set({
    'kind': 'Question',
    'tarih': '2026-11-03',
    'title': 'Change the water pump at the same time?',
    'status': 'Open',
    'system': 'Engine',
  });
  await notes.doc('c1').set({
    'kind': 'Change',
    'tarih': '2026-12-01',
    'title': 'Odometer: 94000 km → 95000 km',
    'status': 'Settled',
    'from': 'app',
  });
  // In the workshop, not tied to a car (owner: the Megafuse was missed).
  await col(db, 'inventory').doc('fuse').set({
    'name': 'Megafuse 80 A',
    'carId': '',
    'state': 'In stock',
    'location': 'Workshop drawer 2',
  });
  await col(db, 'shelf').doc('colourlock').set({
    'name': 'Colourlock leather cleaner',
    'kind': 'Consumable',
    'qty': '1 bottle',
  });
  final photos = p.collection('photos');
  await photos.doc('ph1').set({
    'url': 'https://x/aos.jpg',
    'thumb': 'https://x/aos_t.jpg',
    'tarih': '2026-11-02',
    'role': 'Part number',
    'partNo': '997.107.023',
    'note': 'Box of the Kayser AOS',
    'system': 'Engine',
    'items': ['aos'],
  });
  await photos.doc('ph2').set({
    'url': 'https://x/pump.jpg',
    'tarih': '2026-10-01',
    'role': 'Condition',
    'system': 'Engine',
  });
  await photos.doc('ph3').set({
    'url': 'https://x/seat.jpg',
    'tarih': '2026-12-01',
    'role': 'Condition',
    'system': 'Interior',
  });
  final st = Store('u', db: db)
    ..syncWait = const Duration(milliseconds: 300)
    ..serverGet = (q) => q.get();
  st.start();
  await settleDown();
  return (db, st);
}

String _brief(
  Store st, {
  String? system,
  bool prices = false,
  String question = '',
  String focus = '',
}) => aiBrief(
  car: st.car('p')!,
  system: system,
  question: question,
  focus: focus,
  parts: BriefParts(prices: prices),
  data: BriefData(
    system: system,
    build: st.buildOf('p'),
    items: st.itemsOf('p'),
    jobs: st.jobsOf('p'),
    wishes: st.wishOf('p'),
    maint: st.maintOf('p'),
    notes: st.notesOf('p'),
    workshop: st.items,
    shelf: st.shelf,
    photos: st.photosOf('p'),
  ),
);

Future<Store> _ui(WidgetTester t) async {
  NetPhoto.debugBuilder = (url, fit) => Container(
    color: url.contains('aos')
        ? const Color(0xFF8D6E63)
        : url.contains('pump')
        ? const Color(0xFF546E7A)
        : const Color(0xFF6D4C41),
    child: const Center(child: Icon(Icons.photo, color: Colors.white54)),
  );
  addTearDown(() => NetPhoto.debugBuilder = null);
  if (shots) {
    await t.runAsync(() async {
      await pf.loadFonts();
      // The copied text is shown in the phone's monospace font.
      final mono = File('/tmp/fonts/RobotoMono.ttf');
      if (mono.existsSync()) {
        await (FontLoader('monospace')..addFont(
              Future.value(ByteData.sublistView(mono.readAsBytesSync())),
            ))
            .load();
      }
    });
  }
  t.view.physicalSize = Size(1236, shots ? 2700 : 3600);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  late Store st;
  await t.runAsync(() async {
    final (db, s) = await _garage();
    st = s;
    await col(db, 'garageSettings').doc('main').set({'showAll': false});
    await settleDown();
  });
  return st;
}

Future<void> _open(WidgetTester t, Store st, Widget page) async {
  await t.pumpWidget(
    StoreScope(
      store: st,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
        home: page,
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> _shot(WidgetTester t, String name) async {
  if (!shots) return;
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('shots/ai_support/$name.png'),
  );
}

const _answer = '''
Good, so the Kayser unit stays.

**CONCLUSION**
- **DECIDED:** Fit the Kayser AOS already in hand at the spring 2027 service; no need to buy another.
- **OPEN:** Change the water pump at the same time? Need the part number
  on the fitted pump.
- **REJECTED:** Upgraded "racing" AOS: louder idle, no gain on the road.
''';

void main() {
  group('the text for the AI', () {
    test('rules, car facts and the records, prices left out', () async {
      final (_, st) = await _garage();
      final b = _brief(st, question: 'Which parts do I still need?');
      expect(b, startsWith('RULES FOR THIS CHAT'));
      expect(b, contains('1. Give a direct answer first'));
      expect(b, contains('use your own knowledge'));
      // The workshop and the shelf count as in hand.
      expect(b, contains('IN MY WORKSHOP, NOT TIED TO A CAR (2'));
      expect(b, contains('- Megafuse 80 A · in hand · Workshop drawer 2'));
      expect(b, contains('Colourlock leather cleaner'));
      // What the photos show, told in words.
      expect(b, contains('WHAT MY PHOTOS SHOW (1'));
      expect(b, contains('part no. seen: 997.107.023 · Box of the Kayser'));
      expect(b, contains('"not recorded"'));
      expect(b, contains('Porsche 911 Carrera 4S Cabriolet 997.1 2007'));
      expect(b, contains('95,000 km on'));
      expect(b, contains('- Converted to rear-wheel drive'));
      expect(b, contains('- Colour: BRC metallic (factory: Black)'));
      // An unchanged spec line is not a change.
      expect(b, isNot(contains('Tiptronic')));
      expect(b, contains('Engine: Air-oil separator · Factory original'));
      expect(b, contains('Water pump · not sure'));
      expect(b, contains('Kayser AOS · no. 997.107.023'));
      expect(b, contains('in hand, not fitted'));
      expect(b, contains('Oil service'));
      expect(b, contains('Engine oil 8.5 l; Oil filter'));
      expect(b, contains('Air-oil separator job · must do · planned'));
      expect(b, contains('DECIDED 03.11.2026: AOS at the spring 2027'));
      expect(b, contains('OPEN 03.11.2026: Change the water pump'));
      expect(b, contains('from ChatGPT'));
      // The automatic history is not knowledge.
      expect(b, isNot(contains('Odometer')));
      // No money unless ticked.
      for (final x in ['4321', '987', '210', 'TL', 'EUR']) {
        expect(b, isNot(contains(x)), reason: x);
      }
      expect(b, contains('Which parts do I still need?'));
      expect(b.trim(), endsWith('REJECTED: <an idea we dropped, and why>'));
    });

    test('prices only when ticked', () async {
      final (_, st) = await _garage();
      final b = _brief(st, prices: true);
      expect(b, contains('Engine oil 8.5 l (4321 TL)'));
      expect(b, contains('210 EUR'));
    });

    test('one system: other systems left out, said so', () async {
      final (_, st) = await _garage();
      final e = _brief(st, system: 'Engine', focus: 'Wishlist line: AOS');
      expect(e, contains('This chat is about the Engine only'));
      expect(e, contains('ENGINE: ON THE CAR NOW (2)'));
      expect(e, isNot(contains('Door trim')));
      expect(e, contains('THIS CHAT STARTS FROM\nWishlist line: AOS'));
      expect(e, isNot(contains('Megafuse')));
      expect(_brief(st, system: 'Electrical'), contains('Megafuse 80 A'));
      final i = _brief(st, system: 'Interior');
      expect(i, contains('Door trim'));
      expect(i, isNot(contains('Air-oil separator')));
      expect(i, isNot(contains('Kayser')));
      // Car facts are in every text.
      expect(i, contains('Converted to rear-wheel drive'));
    });

    test('rejected ideas are told as rejected', () async {
      final (db, st) = await _garage();
      await carDoc(db, 'p').collection('notes').doc('r').set({
        'kind': 'Decision',
        'title': 'Racing AOS',
        'status': 'Rejected',
        'system': 'Engine',
      });
      await settleDown();
      expect(_brief(st), contains('REJECTED: Racing AOS'));
    });
  });

  group('reading the CONCLUSION back', () {
    test('markdown bullets, bold labels, a line carried on', () {
      final ls = readConclusion(_answer);
      expect(ls.map((l) => l.kind), ['Decided', 'Open', 'Rejected']);
      expect(ls[0].text, startsWith('Fit the Kayser AOS already in hand'));
      expect(
        ls[1].text,
        'Change the water pump at the same time? Need the part number '
        'on the fitted pump.',
      );
      expect(ls[2].text, startsWith('Upgraded "racing" AOS'));
    });

    test('plain block, several of one kind, the template is skipped', () {
      final ls = readConclusion('''
CONCLUSION
DECIDED: Keep 5 mm spacers
DECIDED: Bilstein B6 from the EU
OPEN: <a question still to answer, and what is needed to answer it>
Rejected - 8 mm rear spacers
''');
      expect(ls.map((l) => '$l'), [
        'Decided: Keep 5 mm spacers',
        'Decided: Bilstein B6 from the EU',
        'Rejected: 8 mm rear spacers',
      ]);
    });

    test('no heading: labelled lines anywhere; nothing labelled: empty', () {
      expect(readConclusion('blah\nOpen question: which plugs?\n'), [
        isA<ConclusionLine>().having((l) => l.text, 'text', 'which plugs?'),
      ]);
      expect(readConclusion('The AOS is fine. Nothing else.'), isEmpty);
    });

    test('the saved entry: who said it, approved, status', () {
      final d = conclusionNote(
        const ConclusionLine('Rejected', 'x'),
        text: 'Racing AOS: louder idle',
        from: 'Gemini',
        today: '2026-12-17',
      );
      expect(d['kind'], 'Decision');
      expect(d['status'], 'Rejected');
      expect(d['from'], 'Gemini');
      expect(d['approved'], '2026-12-17');
      expect(d['system'], 'Engine');
      final o = conclusionNote(
        const ConclusionLine('Open', 'x'),
        text: 'Which plugs?',
        from: 'ChatGPT',
        today: '2026-12-17',
        system: 'Engine',
      );
      expect((o['kind'], o['status']), ('Question', 'Open'));
      final long = conclusionNote(
        const ConclusionLine('Decided', 'x'),
        text:
            'Buy the Bilstein B6 struts from the EU shop. They cost half the '
            'Turkish price, the mounts come from the US, and the shop has '
            'fitted the same set on another 997 last year without trouble.',
        from: 'ChatGPT',
        today: '2026-12-17',
      );
      expect(long['title'], 'Buy the Bilstein B6 struts from the EU shop.');
      expect(long['why'], startsWith('They cost half'));
    });
  });

  testWidgets('Ask an AI page: ticks, counts, preview', (t) async {
    final st = await _ui(t);
    await _open(
      t,
      st,
      AskAiPage(
        car: st.car('p')!,
        system: 'Engine',
        from: 'Wishlist: Air-oil separator job',
        focus: 'Wishlist line: Air-oil separator job',
      ),
    );
    await t.enterText(
      find.byKey(const Key('ai-question')),
      'Which other parts do I still need for the AOS job at the spring 2027 '
      'service? I already have the Kayser AOS.',
    );
    await t.pumpAndSettle();
    expect(find.text('Porsche 997.1 · Engine'), findsOneWidget);
    expect(find.text('Engine: on the car, with part numbers'), findsOneWidget);
    expect(find.text('off'), findsOneWidget);
    await _shot(t, '1-ask-ai');
    await t.tap(find.byTooltip('See what will be copied'));
    await t.pumpAndSettle();
    expect(find.textContaining('RULES FOR THIS CHAT'), findsOneWidget);
    expect(find.textContaining('Kayser AOS'), findsOneWidget);
    await _shot(t, '2-what-ai-gets');
  });

  testWidgets('Save an AI answer: only the lines saved are written', (t) async {
    final st = await _ui(t);
    final before = st.notesOf('p').length;
    await _open(
      t,
      st,
      SaveAnswerPage(car: st.car('p')!, system: 'Engine', initial: _answer),
    );
    expect(find.text('DECIDED'), findsOneWidget);
    expect(find.text('OPEN QUESTION'), findsOneWidget);
    expect(find.text('REJECTED'), findsOneWidget);
    await _shot(t, '3-save-answer');
    expect(st.notesOf('p').length, before);
    await t.tap(find.text('Save').first);
    await t.pumpAndSettle();
    // Skip the open question, save the rejected idea.
    await t.tap(find.text('Skip').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Save').first);
    await t.pumpAndSettle();
    await t.runAsync(settleDown);
    await t.pumpAndSettle();
    final added = st.notesOf('p').where((n) => n.src == 'ai').toList();
    expect(added.length, 2);
    final d = added.firstWhere((n) => n.status == 'Settled');
    expect(d.title, startsWith('Fit the Kayser AOS'));
    expect((d.from, d.kind, d.system), ('ChatGPT', 'Decision', 'Engine'));
    expect(d.approved, isNotEmpty);
    expect(added.where((n) => n.rejected).single.title, contains('racing'));
    expect(added.any((n) => n.open), isFalse);
    expect(find.text('Saved'), findsNWidgets(2));
    expect(find.text('Skipped'), findsOneWidget);
    await _shot(t, '4-saved');
  });

  testWidgets('Knowledge: the facts card, Rejected view, approved by you', (
    t,
  ) async {
    final st = await _ui(t);
    await t.runAsync(() async {
      st.saveDoc(
        st.notesRef('p'),
        conclusionNote(
          const ConclusionLine('Rejected', ''),
          text: 'Upgraded "racing" AOS: louder idle, no gain on the road.',
          from: 'ChatGPT',
          today: '2026-12-17',
          system: 'Engine',
        ),
      );
      st.saveDoc(
        st.notesRef('p'),
        conclusionNote(
          const ConclusionLine('Decided', ''),
          text: 'Fit the Kayser AOS in hand at the spring 2027 service.',
          from: 'ChatGPT',
          today: '2026-12-17',
          system: 'Engine',
        ),
      );
      await settleDown();
    });
    await _open(
      t,
      st,
      Scaffold(
        body: NotebookTab(car: st.car('p')!, initialView: ''),
      ),
    );
    expect(find.text('Car facts for AI'), findsOneWidget);
    expect(
      find.textContaining('Converted to rear-wheel drive'),
      findsOneWidget,
    );
    expect(find.textContaining('approved by you'), findsNWidgets(2));
    expect(find.textContaining('Rejected ·'), findsOneWidget);
    await _shot(t, '5-knowledge');
    await t.scrollUntilVisible(
      find.text('Rejected 1'),
      120,
      scrollable: find
          .descendant(
            of: find.byType(ListView).first,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Rejected 1'));
    await t.pumpAndSettle();
    expect(find.textContaining('racing'), findsOneWidget);
    expect(find.textContaining('Kayser'), findsNothing);
    await t.scrollUntilVisible(
      find.textContaining('Decisions'),
      -120,
      scrollable: find
          .descendant(
            of: find.byType(ListView).first,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Decisions'));
    await t.pumpAndSettle();
    expect(find.textContaining('racing'), findsNothing);

    // The facts box: edited in place, the change is logged.
    await t.tap(find.text('Edit'));
    await t.pumpAndSettle();
    await t.enterText(
      find.byKey(const Key('ai-facts')),
      'Converted to rear-wheel drive',
    );
    await t.tap(find.widgetWithText(FilledButton, 'Save'));
    await t.pumpAndSettle();
    await t.runAsync(settleDown);
    await t.pumpAndSettle();
    expect(st.car('p')!.aiFacts, 'Converted to rear-wheel drive');
    expect(
      st.notesOf('p').where((n) => n.title == 'Car facts for AI updated'),
      hasLength(1),
    );
  });

  test(
    'photo choices: the part own photos first, then part numbers, newest',
    () async {
      final (_, st) = await _garage();
      final all = st.photosOf('p');
      expect(aiPhotoChoices(all, system: 'Engine').map((p) => p.id), [
        'ph1',
        'ph2',
      ]);
      expect(aiPhotoChoices(all).map((p) => p.id), ['ph1', 'ph3', 'ph2']);
      expect(
        aiPhotoChoices(all, system: 'Interior', part: 'aos').map((p) => p.id),
        ['ph1', 'ph3'],
      );
    },
  );

  testWidgets('send with photos: the files and the photo list in the text', (
    t,
  ) async {
    final st = await _ui(t);
    final fetched = <String>[];
    String? sharedText;
    var sharedFiles = <String>[];
    aiPhotoBytes = (url) async {
      fetched.add(url);
      return Uint8List.fromList([1, 2, 3]);
    };
    var shrunk = 0;
    aiShrink = (b) async {
      shrunk++;
      return b;
    };
    aiShare = (text, files) async {
      sharedText = text;
      sharedFiles = [for (final f in files) '${f.mimeType}'];
    };
    await _open(
      t,
      st,
      AskAiPage(
        car: st.car('p')!,
        system: 'Engine',
        part: 'aos',
        from: 'Air-oil separator',
      ),
    );
    // The part's own photo is ticked already.
    expect(find.text('1 of 10'), findsOneWidget);
    expect(find.text('Send with 1 photo'), findsOneWidget);
    await t.scrollUntilVisible(
      find.text('Copy text only'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Copy text only'), findsOneWidget);
    await t.tap(
      find
          .descendant(
            of: find.byKey(const Key('ai-photos')),
            matching: find.byType(GestureDetector),
          )
          .at(1),
    );
    await t.pumpAndSettle();
    expect(find.text('Send with 2 photos'), findsOneWidget);
    await _shot(t, '6-photos');
    await t.ensureVisible(find.byKey(const Key('ai-send')));
    await t.tap(find.byKey(const Key('ai-send')));
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await t.pumpAndSettle();
    expect(fetched, ['https://x/aos.jpg', 'https://x/pump.jpg']);
    expect(sharedFiles, ['image/jpeg', 'image/jpeg']);
    expect(shrunk, 2);
    expect(sharedText, contains('PHOTOS ATTACHED TO THIS MESSAGE (2'));
    expect(sharedText, contains('1. 02.11.2026 · Part number · part no. seen'));
    expect(sharedText, contains('2. 01.10.2026 · Condition'));
  });

  group('Gemini writes the CONCLUSION on one line (owner 2026-12-22)', () {
    const one =
        'CONCLUSION DECIDED: Treat C8OZ-7515-A as an unconfirmed candidate '
        'because the bellhousing has a ball-stud pivot. OPEN: Exact clutch '
        'fork part number; need bellhousing depth and snout OD. REJECTED: '
        'Ordering C8OZ-7515-A solely from the RAN-BM tag, because the fork '
        'must match the pivot geometry.';
    const whole =
        'You cannot safely confirm a single exact clutch fork part number '
        'yet. Keep the window open: it was cut.\n'
        '* RECORD: Your transmission is a Ford 3-speed Toploader.\n'
        '* GENERAL: C8OZ-7515-A is a stamped-steel fork.\n'
        'Note: Please confirm whether you approve the findings above.\n'
        '$one';

    void check(List<ConclusionLine> ls) {
      expect(ls.map((l) => l.kind), ['Decided', 'Open', 'Rejected']);
      expect(
        ls[0].text,
        'Treat C8OZ-7515-A as an unconfirmed candidate because the '
        'bellhousing has a ball-stud pivot.',
      );
      expect(ls[1].text, startsWith('Exact clutch fork part number'));
      expect(ls[2].text, endsWith('must match the pivot geometry.'));
    }

    test('only the conclusion pasted', () => check(readConclusion(one)));
    test('the whole answer pasted', () => check(readConclusion(whole)));
    test('bold labels on one line', () {
      check(
        readConclusion(
          one
              .replaceFirst('CONCLUSION', '**CONCLUSION**')
              .replaceAll('DECIDED:', '**DECIDED:**')
              .replaceAll('OPEN:', '**OPEN:**')
              .replaceAll('REJECTED:', '**REJECTED:**'),
        ),
      );
    });
    test('"open" inside a sentence is not a label', () {
      final ls = readConclusion(
        'CONCLUSION\nDECIDED: Leave the vent open: it breathes better.\n',
      );
      expect(ls.single.text, 'Leave the vent open: it breathes better.');
    });
  });

  testWidgets('the question and the whole answer are kept with the lines', (
    t,
  ) async {
    final st = await _ui(t);
    const whole =
        'Long reasoning here.\nCONCLUSION DECIDED: Keep the 5 mm spacers. '
        'OPEN: Which bolts? REJECTED: 8 mm spacers.';
    await _open(
      t,
      st,
      SaveAnswerPage(
        car: st.car('p')!,
        system: 'Chassis',
        question: 'Which spacers should I keep?',
      ),
    );
    expect(find.text('Which spacers should I keep?'), findsOneWidget);
    await t.enterText(find.byKey(const Key('ai-answer')), whole);
    await t.tap(find.text('Read it'));
    await t.pumpAndSettle();
    expect(find.text('DECIDED'), findsOneWidget);
    expect(find.text('OPEN QUESTION'), findsOneWidget);
    expect(find.text('REJECTED'), findsOneWidget);
    await t.tap(find.text('Save').first);
    await t.pumpAndSettle();
    await t.runAsync(settleDown);
    await t.pumpAndSettle();
    final n = st.notesOf('p').singleWhere((n) => n.src == 'ai');
    expect(n.title, 'Keep the 5 mm spacers.');
    expect(n.question, 'Which spacers should I keep?');
    expect(n.answer, whole);

    // The note shows the chat, and editing the note keeps it.
    await _open(t, st, NoteEditor(car: st.car('p')!, note: n));
    await t.scrollUntilVisible(
      find.byKey(const Key('ai-chat')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    expect(find.text('From a chat with ChatGPT'), findsOneWidget);
    await t.tap(find.byKey(const Key('ai-chat')));
    await t.pumpAndSettle();
    expect(find.textContaining('Long reasoning here.'), findsOneWidget);
    await _shot(t, '7-chat-kept');
    await t.tap(find.text('Save').first);
    await t.pumpAndSettle();
    await t.runAsync(settleDown);
    final kept = st.notesOf('p').singleWhere((x) => x.id == n.id);
    expect(
      (kept.question, kept.answer, kept.approved),
      (n.question, whole, n.approved),
    );
  });

  testWidgets('saved lines go to the system the question was asked under', (
    t,
  ) async {
    final st = await _ui(t);
    // His clutch fork answer: "spring-clip" and "pivot geometry" made the
    // guess Chassis for two of the three lines.
    const one =
        'CONCLUSION DECIDED: Treat C8OZ-7515-A as an unconfirmed candidate '
        'because the bellhousing has a ball-stud pivot and a modified/cut '
        'fork window rather than a standard unmodified spring-clip setup. '
        'OPEN: Exact clutch fork part number. REJECTED: Ordering C8OZ-7515-A '
        'solely from the tag, because the fork must match the bellhousing '
        'pivot geometry.';
    lastSystem['p'] = 'Transmission';
    addTearDown(lastSystem.clear);
    await _open(t, st, SaveAnswerPage(car: st.car('p')!, initial: one));
    for (var i = 0; i < 3; i++) {
      expect(
        find.descendant(
          of: find.byKey(Key('ai-line-system-$i')),
          matching: find.text('Transmission'),
        ),
        findsOneWidget,
        reason: 'line $i',
      );
    }
    // One line changed by hand.
    await t.tap(find.byKey(const Key('ai-line-system-2')));
    await t.pumpAndSettle();
    await t.tap(find.text('Engine').last);
    await t.pumpAndSettle();
    await _shot(t, '8-line-systems');
    for (var i = 0; i < 3; i++) {
      await t.tap(find.text('Save').first);
      await t.pumpAndSettle();
    }
    await t.runAsync(settleDown);
    final saved = {
      for (final n in st.notesOf('p').where((n) => n.src == 'ai'))
        n.status: n.system,
    };
    expect(saved, {
      'Settled': 'Transmission',
      'Open': 'Transmission',
      'Rejected': 'Engine',
    });
  });

  testWidgets('no system known: guessed from the question, one for all', (
    t,
  ) async {
    final st = await _ui(t);
    await _open(
      t,
      st,
      SaveAnswerPage(
        car: st.car('p')!,
        question: 'Which clutch fork fits my Toploader bellhousing?',
        initial: 'CONCLUSION\nDECIDED: Keep the spring-clip.\nOPEN: x y z',
      ),
    );
    expect(find.text('Transmission'), findsNWidgets(3));
    // A chip sets every line at once.
    await t.scrollUntilVisible(
      find.text('Chassis'),
      120,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('ai-systems')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Chassis'));
    await t.pumpAndSettle();
    expect(find.text('Chassis'), findsNWidgets(3));
  });

  test('an old entry with no status still reads as Settled', () {
    final n = NoteEntry('x', {'kind': 'Decision', 'title': 'a'});
    expect((n.status, n.rejected, n.approved), ('Settled', false, ''));
  });

  test('a photo for the AI is made light: 1600 px long side, upright', () {
    final big = im.Image(width: 4000, height: 3000);
    final out = aiPhotoCopy(im.encodeJpg(big, quality: 95));
    final back = im.decodeJpg(out)!;
    expect((back.width, back.height), (1600, 1200));
    final tall = im.decodeJpg(
      aiPhotoCopy(im.encodeJpg(im.Image(width: 3000, height: 4000))),
    )!;
    expect((tall.width, tall.height), (1200, 1600));
    // Not a picture: sent as it is.
    final junk = Uint8List.fromList([1, 2, 3]);
    expect(aiPhotoCopy(junk), junk);
  });
}
