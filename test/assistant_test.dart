// The in-app assistant (owner 2026-12-24): each question goes only to the
// AI whose button was tapped, the answer shows the records and web pages it
// used, and nothing is written to the records by it. The server part has
// its own tests (functions/assistant.test.js). With SHOTS=1 this also
// writes screenshots.
import 'dart:convert';

import 'package:carprojects/ai_brief.dart';
import 'package:carprojects/assistant.dart';
import 'package:carprojects/screens/ask_ai.dart';
import 'package:carprojects/screens/assistant.dart';
import 'package:carprojects/screens/inventory.dart' show ItemPage;
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'ai_support_test.dart' show aiGarage, aiOpen, aiUi;
import 'parts_first_test.dart' show shots;

typedef Asked = ({Ai ai, Web web, String records, List<Map<String, String>> m});

(String, List<BriefRecord>) _records(Store st, {bool prices = false}) =>
    assistantRecords(
      car: st.car('p')!,
      prices: prices,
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
      expect('[R'.allMatches(text).length, recs.length);
      expect(_records(st, prices: true).$1, contains('4321 TL'));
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
            },
          }),
          200,
        );
      });
      expect((a.text, a.searches, a.sources.single.title), ('ok', 1, 'T'));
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
          }) async {
            final a = (ai: ai, web: web, records: records, m: messages);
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
