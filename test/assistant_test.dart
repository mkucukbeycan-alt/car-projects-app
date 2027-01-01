// The in-app assistant (owner 2026-12-24): each question goes only to the
// AI whose button was tapped, the answer shows the records and web pages it
// used, and nothing is written to the records by it. The server part has
// its own tests (functions/assistant.test.js). With SHOTS=1 this also
// writes screenshots.
import 'dart:async';
import 'dart:convert';

import 'package:carprojects/ai_brief.dart';
import 'package:carprojects/assistant.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/privacy.dart' show amountGone;
import 'package:carprojects/screens/ask_ai.dart';
import 'package:carprojects/screens/assistant.dart';
import 'package:carprojects/screens/inventory.dart' show ItemPage;
import 'package:carprojects/screens/notebook.dart' show NoteEditor;
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'ai_support_test.dart' show aiGarage, aiOpen, aiUi;
import 'parts_first_test.dart' show shots;

typedef Asked = ({
  Ai ai,
  Web web,
  String records,
  List<Map<String, String>> m,
  Map<String, String> photos,
  List<int> attached,
  Map<String, String> documents,
});

(String, List<BriefRecord>) _records(Store st, {bool prices = false}) =>
    assistantRecords(
      car: st.car('p')!,
      prices: prices,
      photos: st.photosOf('p'),
      documents: st.technicalDocsOf('p'),
      data: BriefData(
        system: null,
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

int _no(String records, String line) =>
    int.parse(RegExp('- \\[R(\\d+)\\] $line').firstMatch(records)![1]!);

/// A picture of one dot.
final _dot = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

Future<void> _shot(WidgetTester t, String name) async {
  if (!shots) return;
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('shots/assistant/$name.png'),
  );
}

void main() {
  group('the records sent', () {
    test('numbered, no rules, no question, no prices unless ticked', () async {
      final (_, st) = await aiGarage();
      final (text, recs) = _records(st);
      expect(text, startsWith('THE RECORDS OF THIS CAR'));
      expect(text, isNot(contains('RULES FOR THIS CHAT')));
      expect(text, isNot(contains('MY QUESTION')));
      expect(text, contains('all prices and costs'));
      for (final x in ['4321', '987', '210', 'EUR']) {
        expect(text, isNot(contains(x)), reason: x);
      }
      final k = recs[_no(text, 'Kayser AOS') - 1];
      expect((k.kind, k.title), ('Spare', 'Kayser AOS'));
      expect(recs[_no(text, 'Megafuse 80 A') - 1].kind, 'Workshop');
      expect(recs.map((r) => r.no), [for (var i = 1; i <= recs.length; i++) i]);
      expect('- [R'.allMatches(text).length, recs.length);
      expect(_records(st, prices: true).$1, contains('4321 TL'));
    });

    final car = Car('c', {'make': 'Ford', 'model': 'Mustang II'});
    BriefData data({
      List<BuildItem> build = const [],
      List<Item> items = const [],
      List<Job> jobs = const [],
      List<WishItem> wishes = const [],
      List<MaintItem> maint = const [],
      List<NoteEntry> notes = const [],
    }) => BriefData(
      system: null,
      build: build,
      items: items,
      jobs: jobs,
      wishes: wishes,
      maint: maint,
      notes: notes,
    );

    test('notes go whole, with the amounts in them only when ticked', () {
      final long = '${'word ' * 200}paid 450 EUR, the end';
      final d = data(
        jobs: [
          Job('j', {'title': 'Seals', 'note': long}),
        ],
        items: [
          Item('i', {'name': 'Pump 80 EUR', 'note': long}),
        ],
        notes: [
          NoteEntry('n', {'kind': 'Note', 'title': 'Shop', 'outcome': long}),
        ],
      );
      final off = assistantRecords(car: car, data: d).$1;
      expect('paid $amountGone, the end'.allMatches(off), hasLength(3));
      expect(off, contains('Pump $amountGone'));
      expect(off, isNot(contains('450')));
      final on = assistantRecords(car: car, data: d, prices: true).$1;
      expect('paid 450 EUR, the end'.allMatches(on), hasLength(3));
      expect(on, isNot(contains(amountGone)));
      // The text to copy is cut, and has no amounts either.
      final copied = aiBrief(
        car: car,
        data: d,
        parts: const BriefParts(),
        question: 'Is 300 EUR fair?',
      );
      expect(copied, contains('…'));
      expect(copied, isNot(contains('80 EUR')));
      expect(copied, contains('Is 300 EUR fair?'));
    });

    test('linked records name each other', () {
      final (text, recs) = assistantRecords(
        car: car,
        photos: [
          CarPhoto('ph', {
            'url': 'https://x/1.jpg',
            'items': ['lens'],
          }),
        ],
        data: data(
          build: [
            BuildItem('house', {'name': 'Housing', 'place': 'Off the car'}),
            BuildItem('lens', {
              'name': 'Lens',
              'place': 'Off the car',
              'on': 'house',
              'items': ['lensItem'],
            }),
            BuildItem('pump', {
              'name': 'Pump',
              'place': 'Fitted',
              'items': ['pumpItem'],
            }),
          ],
          items: [
            Item('lensItem', {'name': 'Lens in box', 'state': 'In stock'}),
          ],
          jobs: [
            Job('j', {
              'title': 'Pump change',
              'parts': [
                {'e': '1', 'act': 'fitted', 'item': 'pumpItem'},
                {'e': '2', 'act': 'removed', 'item': 'gone'},
              ],
              'maint': ['m'],
              'photos': ['ph'],
            }),
          ],
          maint: [
            MaintItem('m', {'item': 'Coolant'}),
          ],
        ),
      );
      int no(String t) => recs.firstWhere((r) => r.title == t).no;
      String lineOf(String t) =>
          text.split('\n').firstWhere((l) => l.startsWith('- [R${no(t)}]'));
      expect(
        lineOf('Lens'),
        endsWith(
          'the same part as [R${no('Lens in box')}] · '
          'fitted on [R${no('Housing')}]',
        ),
      );
      expect(
        lineOf('Lens in box'),
        endsWith('the same part as [R${no('Lens')}]'),
      );
      final photo = recs.firstWhere((r) => r.kind == 'Photo').no;
      // A fitted piece has no line of its own: its place on the car is named.
      expect(
        lineOf('Pump change'),
        endsWith(
          'Pump change · fitted [R${no('Pump')}] · '
          'carried out [R${no('Coolant')}] · photos [R$photo]',
        ),
      );
      expect(text, isNot(contains('\u0001')));
    });

    test('an accepted AI line is not told as checked', () {
      final saved = conclusionNote(
        const ConclusionLine('Decided', 'x'),
        text: 'The fork fits',
        from: 'Claude',
        today: '2027-01-01',
      );
      String line(Map<String, dynamic> m) => assistantRecords(
        car: car,
        data: data(notes: [NoteEntry('n', m)]),
      ).$1.split('\n').firstWhere((l) => l.contains('The fork fits'));
      const open = 'from Claude · accepted by me, not checked';
      expect(line(saved), endsWith(open));
      // As it was stored until now.
      expect(line({...saved, 'confidence': 'Confirmed'}), endsWith(open));
      expect(
        line({...saved, 'confidence': 'Confirmed', 'checked': true}),
        endsWith('accepted and checked by me'),
      );
      // His own decisions are told as before.
      expect(
        line({...saved, 'src': '', 'from': '', 'confidence': 'Confirmed'}),
        endsWith('The fork fits'),
      );
    });
  });

  group('reading an answer', () {
    BriefRecord rec(int no) => BriefRecord(no, 'Spare', 'x$no', no);
    final all = [rec(1), rec(2), rec(12)];
    test('record numbers become the numbers of the list below', () {
      final r = readReply('Yes [R12]. Also [R2, R12] and [R2][R1].', all);
      expect(r.text, 'Yes [1]. Also [2, 1] and [2] [3].');
      expect(r.used.map((x) => x.no), [12, 2, 1]);
      expect(r.unknown, isFalse);
    });
    test('a record that does not exist is dropped and said', () {
      final r = readReply('Yes [R99].', all);
      expect((r.text, r.used.length, r.unknown), ('Yes.', 0, true));
    });
    test('the CONCLUSION block is not shown twice', () {
      final r = readReply('Use it.\n\nCONCLUSION\nDECIDED: Fit it [R1]', all);
      expect(r.text, 'Use it.');
      expect(readReply('In conclusion, fine.', all).text, contains('fine'));
    });
  });

  group('the line to the server part', () {
    Future<AssistantAnswer> post(
      Ai ai,
      Future<http.Response> Function(http.Request) reply,
    ) => postQuestion(
      ai: ai,
      web: Web.auto,
      records: 'r',
      messages: [
        {'role': 'user', 'text': 'q'},
      ],
      token: 'tok',
      client: MockClient(reply),
    );

    test('names the AI asked, once, with the sign-in', () async {
      final sent = <http.Request>[];
      final a = await post(Ai.claude, (r) async {
        sent.add(r);
        return http.Response(
          jsonEncode({
            'result': {
              'provider': 'claude',
              'text': 'ok',
              'web': {
                'searches': 1,
                'queries': ['q'],
                'sources': [
                  {'title': 'T', 'url': 'https://x.example/'},
                ],
              },
              'documents': {
                'read': [
                  {'no': 9, 'page': 45},
                  {'no': 9, 'page': 46},
                ],
                'failed': [10],
              },
              'cost': 0.2,
              'tokens': {'read': 7, 'written': 3},
            },
          }),
          200,
        );
      });
      expect((a.text, a.searches, a.sources.single.title), ('ok', 1, 'T'));
      expect(a.pages, {
        9: [45, 46],
      });
      expect((a.unopenedDocs, a.cost, a.tokensRead), (1, 0.2, 7));
      expect(sent.single.headers['Authorization'], 'Bearer tok');
      final d = (jsonDecode(sent.single.body) as Map)['data'] as Map;
      expect((d['provider'], d['web']), ('claude', 'auto'));
      expect(sent.single.body.toLowerCase(), isNot(contains('gemini')));
    });

    test('a failure is told and not tried anywhere else', () async {
      var n = 0;
      await expectLater(
        post(Ai.claude, (r) async {
          n++;
          return http.Response(
            '{"error":{"status":"RESOURCE_EXHAUSTED",'
            '"message":"Claude has no credit left."}}',
            429,
          );
        }),
        throwsA(
          isA<AssistantException>().having(
            (e) => e.message,
            'message',
            'Claude has no credit left.',
          ),
        ),
      );
      expect(n, 1);
      await expectLater(
        post(Ai.gemini, (r) async => http.Response('<html>', 404)),
        throwsA(
          isA<AssistantException>().having(
            (e) => e.message,
            'message',
            contains('not set up yet'),
          ),
        ),
      );
    });
  });

  group('the page', () {
    late List<Asked> asked;
    late Future<AssistantAnswer> Function(Asked) reply;
    setUp(() {
      asked = [];
      assistantChats.clear();
      final before = askAssistant;
      askAssistant =
          ({
            required ai,
            required web,
            required records,
            required messages,
            required photos,
            required attached,
            required documents,
          }) async {
            final a = (
              ai: ai,
              web: web,
              records: records,
              m: messages,
              photos: photos,
              attached: attached,
              documents: documents,
            );
            asked.add(a);
            return reply(a);
          };
      addTearDown(() => askAssistant = before);
    });

    Future<Store> open(WidgetTester t) async {
      final st = await aiUi(t);
      await aiOpen(t, st, AssistantPage(car: st.car('p')!));
      return st;
    }

    Future<void> ask(WidgetTester t, Ai ai, String q) async {
      await t.enterText(find.byKey(const Key('assistant-question')), q);
      await t.tap(find.byKey(Key('assistant-ask-${ai.name}')));
      await t.pumpAndSettle();
    }

    testWidgets('a question goes only to the AI tapped; its failure stays '
        'there', (t) async {
      await open(t);
      expect(asked, isEmpty);
      reply = (a) async => throw const AssistantException('No credit left.');
      await ask(t, Ai.claude, 'Do I have an AOS?');
      expect(asked.map((a) => a.ai), [Ai.claude]);
      expect(find.text('No credit left.'), findsOneWidget);
      // The question is back in the box, for him to send where he wants.
      expect(
        t
            .widget<TextField>(find.byKey(const Key('assistant-question')))
            .controller!
            .text,
        'Do I have an AOS?',
      );
      reply = (a) async => AssistantAnswer(a.ai, 'Yes.');
      await ask(t, Ai.claude, 'And now?');
      expect(asked.map((a) => a.ai), [Ai.claude, Ai.claude]);
      // The failed question is not told as if it had been answered.
      expect(asked.last.m, hasLength(1));
      await ask(t, Ai.gemini, 'What does Gemini say?');
      expect(asked.last.ai, Ai.gemini);
      expect(asked.last.m, hasLength(3));
      await ask(t, Ai.claude, 'Back to Claude');
      expect(asked.map((a) => a.ai), [
        Ai.claude,
        Ai.claude,
        Ai.gemini,
        Ai.claude,
      ]);
    });

    testWidgets('the web switch: if needed, yes for one question, no', (
      t,
    ) async {
      await open(t);
      reply = (a) async => AssistantAnswer(a.ai, 'ok');
      await ask(t, Ai.claude, '1');
      await t.tap(find.byKey(const Key('assistant-web-on')));
      await ask(t, Ai.claude, '2');
      expect(find.text('It did not search the web.'), findsOneWidget);
      await ask(t, Ai.claude, '3');
      await t.tap(find.byKey(const Key('assistant-web-off')));
      await ask(t, Ai.claude, '4');
      await ask(t, Ai.claude, '5');
      expect(asked.map((a) => a.web), [
        Web.auto,
        Web.on,
        Web.auto,
        Web.off,
        Web.off,
      ]);
    });

    testWidgets('prices go only when ticked', (t) async {
      await open(t);
      reply = (a) async => AssistantAnswer(a.ai, 'ok');
      await ask(t, Ai.claude, '1');
      await t.tap(find.byKey(const Key('assistant-prices')));
      await ask(t, Ai.claude, '2');
      expect(asked[0].records, isNot(contains('4321')));
      expect(asked[1].records, contains('4321'));
    });

    testWidgets('amounts in earlier answers: not to the other AI, and not '
        'after prices were on', (t) async {
      await open(t);
      reply = (a) async => AssistantAnswer(a.ai, 'A new one costs 99 EUR.');
      await ask(t, Ai.claude, 'Is 80 EUR fair?');
      expect(asked.last.m.single['text'], 'Is 80 EUR fair?');
      await ask(t, Ai.claude, '2');
      // Claude was told and said these without the prices: it keeps them.
      expect(asked.last.m[0]['text'], 'Is 80 EUR fair?');
      expect(asked.last.m[1]['text'], contains('99 EUR'));
      await ask(t, Ai.gemini, '3');
      expect(asked.last.m[0]['text'], 'Is $amountGone fair?');
      expect(asked.last.m[1]['text'], isNot(contains('99')));
      await t.tap(find.byKey(const Key('assistant-prices')));
      await ask(t, Ai.gemini, '4');
      expect(asked.last.m[1]['text'], contains('99 EUR'));
      await t.tap(find.byKey(const Key('assistant-prices')));
      await ask(t, Ai.gemini, '5');
      expect(asked.last.m[5]['text'], contains('99 EUR')); // question 3
      expect(asked.last.m[7]['text'], isNot(contains('99'))); // question 4
    });

    testWidgets('See what is sent shows the text and sends nothing', (t) async {
      await open(t);
      reply = (a) async => AssistantAnswer(a.ai, 'It costs 99 EUR.');
      await ask(t, Ai.claude, 'First');
      await t.enterText(
        find.byKey(const Key('assistant-question')),
        'My next question',
      );
      await t.tap(find.byKey(const Key('assistant-preview')));
      await t.pumpAndSettle();
      expect(find.text('My next question'), findsOneWidget);
      expect(find.textContaining('No amounts to take out'), findsOneWidget);
      expect(find.textContaining('Claude already read'), findsOneWidget);
      expect(find.text('Answer: It costs 99 EUR.'), findsOneWidget);
      await _shot(t, '9-what-is-sent');
      await t.tap(find.byKey(const Key('preview-gemini')));
      await t.pumpAndSettle();
      expect(find.textContaining('1 amount taken out'), findsOneWidget);
      expect(find.textContaining('already read'), findsNothing);
      expect(find.text('Answer: It costs $amountGone.'), findsOneWidget);
      expect(asked, hasLength(1));
    });

    testWidgets('records and pages used are shown and open; nothing is '
        'written until he saves', (t) async {
      final st = await open(t);
      final notes = st.notesOf('p').length;
      reply = (a) async => AssistantAnswer(
        a.ai,
        '**Yes, you have one.** A new Kayser air-oil separator is on garage '
        'shelf B, not fitted yet [R${_no(a.records, 'Kayser AOS')}].\n\n'
        'You decided to change it at the spring 2027 service '
        '[R${_no(a.records, 'DECIDED 03.11.2026: AOS')}].\n\n'
        'It is still sold new; pelicanparts.example lists it in stock.\n\n'
        'CONCLUSION\nDECIDED: Fit the Kayser AOS in hand '
        '[R${_no(a.records, 'Kayser AOS')}]\n',
        searches: 1,
        queries: const ['997.107.023 air oil separator'],
        sources: const [
          WebSource('Air-oil separator 997', 'https://pelicanparts.example/a'),
        ],
      );
      await _shot(t, '1-empty');
      await ask(t, Ai.claude, 'Do I have an AOS for the spring service?');
      expect(find.textContaining('CONCLUSION'), findsNothing);
      expect(find.text('Searched the web (1):'), findsOneWidget);
      expect(find.textContaining('pelicanparts.example'), findsWidgets);
      expect(
        find.text('2. Knowledge · AOS at the spring 2027 service'),
        findsOneWidget,
      );
      await _shot(t, '2-answer');
      await t.tap(find.text('1. Spare · Kayser AOS'));
      await t.pumpAndSettle();
      expect(find.byType(ItemPage), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();

      await t.tap(find.text('Review 1 line to keep'));
      await t.pumpAndSettle();
      expect(find.byType(SaveAnswerPage), findsOneWidget);
      expect(find.textContaining('[R'), findsNothing);
      expect(st.notesOf('p').length, notes);
    });

    testWidgets('photos: offered to the AI tapped, picked ones attached, '
        'the ones looked at shown', (t) async {
      await open(t);
      reply = (a) async {
        final no = a.photos.keys.map(int.parse).toList();
        return AssistantAnswer(
          a.ai,
          'The label reads **997.107.023** [R${no.first}].',
          seen: [no.first],
          unopened: 1,
        );
      };
      await ask(t, Ai.claude, 'What is the number on the AOS box?');
      final a = asked.single;
      // Every photo is listed, also one with nothing written on it.
      expect(a.records, contains('MY PHOTOS (3 of 3)'));
      expect(a.records, contains('shows: Air-oil separator'));
      expect(a.photos.values, contains('https://x/aos.jpg'));
      expect(a.photos, hasLength(3));
      expect(a.attached, isEmpty);
      expect(
        find.text('It looked at 1 photo, 1 could not be opened.'),
        findsOneWidget,
      );
      await _shot(t, '4-photo-answer');

      await t.tap(find.byKey(const Key('assistant-photos')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('assistant-photo-ph2')));
      await t.pumpAndSettle();
      expect(find.text('Photos · 1 of 8'), findsOneWidget);
      await _shot(t, '5-pick-photos');
      await t.tap(find.byKey(const Key('assistant-photos-done')));
      await t.pumpAndSettle();
      expect(find.text('1 photo'), findsOneWidget);
      await ask(t, Ai.gemini, 'And this one?');
      expect(asked.last.ai, Ai.gemini);
      expect(
        asked.last.photos['${asked.last.attached.single}'],
        'https://x/pump.jpg',
      );
      expect(
        find.text(
          'You picked 1 photo. It looked at 1 photo, 1 could not be opened.',
        ),
        findsOneWidget,
      );
      // Picked for one question only.
      expect(find.text('Pick photos'), findsOneWidget);
      await ask(t, Ai.gemini, 'Next');
      expect(asked.last.attached, isEmpty);
    });

    testWidgets('documents: technical ones are offered, papers never; the '
        'pages read are shown and open', (t) async {
      final st = await aiUi(t);
      LibraryItem doc(String id, String kind, {List<String> cars = const []}) =>
          LibraryItem(id, {
            'kind': kind,
            'title': 'T-$id',
            'url': 'https://x/$id.pdf',
            'mime': 'application/pdf',
            'cars': cars,
          });
      st.library = [
        doc('shop', 'Workshop manual', cars: ['p']),
        doc('bulletin', 'Technical bulletin'),
        doc('othercar', 'Workshop manual', cars: ['m']),
        for (final k in [
          'Registration',
          'Insurance',
          'Inspection',
          'Invoice',
          'Other',
        ])
          doc(k, k, cars: ['p']),
      ];
      await aiOpen(t, st, AssistantPage(car: st.car('p')!));
      reply = (a) async {
        final no = _no(a.records, 'Workshop manual');
        return AssistantAnswer(
          a.ai,
          'The workshop manual gives **25 Nm** for the filter housing, file '
          'page 45, printed 17-12 [R$no].\n\nIt describes the car as built. '
          'Your records don\'t say which housing is fitted now.',
          pages: {
            no: [46, 45],
          },
          unopenedDocs: 1,
          cost: 0.184,
          tokensRead: 41200,
          tokensWritten: 830,
        );
      };
      await ask(t, Ai.claude, 'Torque for the oil filter housing?');
      final a = asked.single;
      expect(a.documents.values, [
        'https://x/shop.pdf',
        'https://x/bulletin.pdf',
      ]);
      expect(a.records, contains('MY DOCUMENTS (2)'));
      for (final k in ['T-Reg', 'T-Ins', 'T-Inv', 'T-Other', 'T-othercar']) {
        expect(a.records, isNot(contains(k)), reason: k);
      }
      expect(
        find.text('41k tokens read, 830 written · about \$0.18'),
        findsOneWidget,
      );
      expect(
        find.text('A document could not be opened, or not all of it.'),
        findsOneWidget,
      );
      await _shot(t, '8-document-answer');

      final seen = <(String, int)>[];
      final before = documentPage;
      addTearDown(() => documentPage = before);
      documentPage = (url, page) async {
        seen.add((url, page));
        return (_dot, 300);
      };
      await t.tap(find.text('File page 45'));
      await t.pumpAndSettle();
      expect(find.text('File page 45 of 300'), findsOneWidget);
      await t.tap(find.byTooltip('Next page'));
      await t.pumpAndSettle();
      expect(seen, [('https://x/shop.pdf', 45), ('https://x/shop.pdf', 46)]);
    });

    test('a photo left out of presentations goes only when he picks it', () {
      final p = CarPhoto('x', {'url': 'https://x/plate.jpg', 'leaveOut': true});
      final r = [BriefRecord(5, 'Photo', 'x', p)];
      expect(photoLinks(r), isEmpty);
      expect(photoLinks(r, picked: {'x'}), {'5': 'https://x/plate.jpg'});
    });

    test('a photo of a receipt goes only with prices or when picked', () {
      final p = CarPhoto('x', {'url': 'https://x/r.jpg', 'role': 'Receipt'});
      final r = [BriefRecord(5, 'Photo', 'x', p)];
      expect(photoLinks(r), isEmpty);
      expect(photoLinks(r, prices: true), hasLength(1));
      expect(photoLinks(r, picked: {'x'}), hasLength(1));
    });

    testWidgets('numbers of changed records are left out of the chat', (
      t,
    ) async {
      final st = await open(t);
      reply = (a) async => AssistantAnswer(a.ai, 'Yes [R1].');
      await ask(t, Ai.claude, '1');
      await ask(t, Ai.claude, '2');
      expect(asked.last.m[1]['text'], 'Yes [R1].');
      await t.runAsync(() async {
        st.saveCar({'aiFacts': 'Changed'}, id: 'p');
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await t.pumpAndSettle();
      await ask(t, Ai.claude, '3');
      expect(asked.last.m[1]['text'], 'Yes.');
    });

    testWidgets('Stop ends the wait, and the late answer is dropped', (
      t,
    ) async {
      await open(t);
      final late = Completer<AssistantAnswer>();
      reply = (_) => late.future;
      const box = Key('assistant-question');
      await t.enterText(find.byKey(box), 'Does the kit fit?');
      await t.tap(find.byKey(const Key('assistant-ask-gemini')));
      await t.pump();
      expect(find.textContaining('Gemini is reading'), findsOneWidget);
      await t.tap(find.byKey(const Key('assistant-stop')));
      await t.pumpAndSettle();
      expect(find.textContaining('Stopped.'), findsOneWidget);
      expect(
        t.widget<TextField>(find.byKey(box)).controller!.text,
        'Does the kit fit?',
      );
      reply = (a) async => AssistantAnswer(a.ai, 'Yes, it fits.');
      await t.tap(find.byKey(const Key('assistant-ask-claude')));
      await t.pumpAndSettle();
      late.complete(const AssistantAnswer(Ai.gemini, 'Too late.'));
      await t.pumpAndSettle();
      expect(find.text('Yes, it fits.'), findsOneWidget);
      expect(find.text('Too late.'), findsNothing);
      expect(t.widget<TextField>(find.byKey(box)).controller!.text, isEmpty);
    });

    testWidgets('an answer that comes after leaving and coming back shows', (
      t,
    ) async {
      final st = await open(t);
      final late = Completer<AssistantAnswer>();
      reply = (_) => late.future;
      await t.enterText(
        find.byKey(const Key('assistant-question')),
        'Does the kit fit?',
      );
      await t.tap(find.byKey(const Key('assistant-ask-gemini')));
      await t.pump();
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(
        StoreScope(
          store: st,
          child: MaterialApp(home: AssistantPage(car: st.car('p')!)),
        ),
      );
      await t.pump();
      expect(find.textContaining('Gemini is reading'), findsOneWidget);
      late.complete(const AssistantAnswer(Ai.gemini, 'Yes, it fits.'));
      await t.pumpAndSettle();
      expect(find.text('Yes, it fits.'), findsOneWidget);
    });

    testWidgets('Save chat keeps every answered question in one note, and '
        'brings it up to date', (t) async {
      final st = await open(t);
      final before = {for (final n in st.notesOf('p')) n.id};
      List<NoteEntry> added() => [
        for (final n in st.notesOf('p'))
          if (!before.contains(n.id)) n,
      ];
      const save = Key('assistant-save-chat');
      expect(find.byKey(save), findsNothing);
      reply = (a) async => throw const AssistantException('No credit left.');
      await ask(t, Ai.gemini, 'Lost question');
      expect(find.byKey(save), findsNothing);

      reply = (a) async => AssistantAnswer(
        a.ai,
        '**Yes**, on shelf B [R${_no(a.records, 'Kayser AOS')}].\n\n'
        'CONCLUSION\nDECIDED: Fit it in spring',
        seen: const [1],
        sources: const [WebSource('AOS 997', 'https://parts.example/a')],
      );
      await ask(t, Ai.claude, 'Do I have an AOS?');
      await _shot(t, '6-save-chat');
      await t.tap(find.byKey(save));
      await t.pumpAndSettle();
      final n = added().single;
      expect(
        (n.kind, n.title, n.from, n.isChat),
        ('Note', 'Do I have an AOS?', 'Claude', true),
      );
      expect(n.answer, contains('YOU ASKED CLAUDE:\nDo I have an AOS?'));
      expect(n.answer, contains('Yes, on shelf B.'));
      expect(n.answer, contains('DECIDED: Fit it in spring'));
      expect(n.answer, contains('- Spare: Kayser AOS'));
      expect(n.answer, contains('looked at 1 photo.'));
      expect(n.answer, contains('https://parts.example/a'));
      expect(n.answer, isNot(contains('Lost question')));
      expect(n.answer, isNot(contains('[R')));
      // Nothing new to save.
      expect(t.widget<TextButton>(find.byKey(save)).onPressed, isNull);

      // A title he changed stays; the chat itself is brought up to date.
      await st.notesRef('p').doc(n.id).update({'title': 'AOS in hand'});
      await t.pumpAndSettle();
      reply = (a) async => AssistantAnswer(a.ai, 'About 2 hours.');
      await ask(t, Ai.gemini, 'How long does it take?');
      // A saved chat is never told to an AI as a record.
      expect(asked.last.records, isNot(contains('AOS in hand')));
      await t.tap(find.byKey(save));
      await t.pumpAndSettle();
      final again = added().single;
      expect(
        (again.id, again.title, again.from),
        (n.id, 'AOS in hand', 'Claude and Gemini'),
      );
      expect(again.answer, contains('Yes, on shelf B.'));
      expect(again.answer, contains('GEMINI ANSWERED:\nAbout 2 hours.'));

      // Deleted in Knowledge: saving after another answer makes a new one.
      await st.notesRef('p').doc(n.id).delete();
      await t.pumpAndSettle();
      await ask(t, Ai.claude, 'Thanks');
      await t.tap(find.byKey(save));
      await t.pumpAndSettle();
      expect(added().single.id, isNot(n.id));

      await aiOpen(t, st, NoteEditor(car: st.car('p')!, note: added().single));
      await t.tap(find.byKey(const Key('ai-chat')));
      await t.pumpAndSettle();
      expect(find.text('THE WHOLE CHAT'), findsOneWidget);
      await _shot(t, '7-saved-chat');
    });

    testWidgets('opened from Ask an AI, with the question typed there', (
      t,
    ) async {
      final st = await aiUi(t);
      await aiOpen(
        t,
        st,
        AskAiPage(car: st.car('p')!, focus: 'Wishlist line: AOS'),
      );
      await t.enterText(find.byKey(const Key('ai-question')), 'What else?');
      await t.pumpAndSettle();
      await _shot(t, '3-ask-an-ai');
      await t.tap(find.byKey(const Key('ai-in-app')));
      await t.pumpAndSettle();
      reply = (a) async => AssistantAnswer(a.ai, 'ok');
      await t.tap(find.byKey(const Key('assistant-ask-gemini')));
      await t.pumpAndSettle();
      expect(asked.single.m.single['text'], contains('Wishlist line: AOS'));
      expect(asked.single.m.single['text'], endsWith('What else?'));
    });
  });
}
