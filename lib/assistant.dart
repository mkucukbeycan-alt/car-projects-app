// The in-app assistant's line to its server part (functions/). The Claude
// and Gemini keys are only there, never in the app.
//
// Owner 2026-12-24: nothing goes to Gemini unless he picks Gemini for that
// question. So every question names its AI, there is no default, and an AI
// that fails is an error: the app never asks the other one by itself.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:http/http.dart' as http;

import 'ai_brief.dart';
import 'models.dart' show CarDoc, CarPhoto, chatSrc;
import 'privacy.dart' show withoutAmounts;
import 'systems.dart';

enum Ai {
  claude('Claude'),
  gemini('Gemini');

  final String label;
  const Ai(this.label);
}

/// Web search for a question: the AI decides, always, or never.
enum Web {
  auto('If needed'),
  on('Yes'),
  off('No');

  final String label;
  const Web(this.label);
}

/// Most photos looked at for one question (the server part's limit too).
const maxAssistantPhotos = 8;

const assistantUrl =
    'https://europe-west1-diecast-inventory-72605.cloudfunctions.net/assistant';

/// Something the owner can be told as it is.
class AssistantException implements Exception {
  final String message;
  const AssistantException(this.message);
  @override
  String toString() => message;
}

/// A page the AI named as its source.
class WebSource {
  final String title, url;
  const WebSource(this.title, this.url);
}

class AssistantAnswer {
  final Ai ai;
  final String text;

  /// True when the answer stopped at its length limit.
  final bool cut;

  /// Web searches made, what was searched for, and the pages used.
  final int searches;
  final List<String> queries;
  final List<WebSource> sources;

  /// True when a search was allowed but this AI's key can't search.
  final bool noWeb;

  /// Numbers of the photos it looked at, and how many could not be opened.
  final List<int> seen;
  final int unopened;

  /// Pages it read of each document, by record number, and how many
  /// documents could not be opened.
  final Map<int, List<int>> pages;
  final int unopenedDocs;

  /// Estimated cost in US dollars; null when it is not known (Gemini, whose
  /// key may be a free one).
  final double? cost;

  /// Tokens (about 3/4 of a word each) read and written over all rounds.
  final int tokensRead, tokensWritten;

  const AssistantAnswer(
    this.ai,
    this.text, {
    this.cut = false,
    this.searches = 0,
    this.queries = const [],
    this.sources = const [],
    this.noWeb = false,
    this.seen = const [],
    this.unopened = 0,
    this.pages = const {},
    this.unopenedDocs = 0,
    this.cost,
    this.tokensRead = 0,
    this.tokensWritten = 0,
  });
}

/// One question and its answer (null while waiting, or when it failed).
class Turn {
  final Ai ai;
  final Web web;
  final String question;

  /// The question as sent, with what it started from.
  final String sent;

  /// The records as sent with this question, to open the ones it used.
  final List<BriefRecord> records;
  AssistantAnswer? answer;
  String error = '';

  /// Ids of the photos he picked for it.
  final Set<String> picked;

  /// Picked photos that have no stored picture, so could not be sent.
  final int missing;

  /// True when amounts of money went along ("Send prices" was on).
  final bool prices;

  /// The records text that went with it: its record numbers belong to it.
  final String recordsText;

  /// When it was asked, and how long the answer took.
  final _asked = Stopwatch()..start();
  Duration took = Duration.zero;
  Turn(
    this.ai,
    this.web,
    this.question,
    this.records, {
    String? sent,
    this.picked = const {},
    this.missing = 0,
    this.prices = false,
    this.recordsText = '',
  }) : sent = sent ?? question;
  bool get waiting => answer == null && error.isEmpty;
}

/// Earlier questions sent along with a new one.
const _turnsSent = 10;

/// A chat about one car. Kept while the app is open; what is worth keeping
/// goes into Knowledge, line by line, when the owner saves it.
class AssistantChat extends ChangeNotifier {
  final turns = <Turn>[];

  /// Ends [turn] with its answer or an error and tells the page on screen,
  /// which may be a newer one than the page that asked. An answer that
  /// comes after he tapped Stop is dropped, and false returned.
  bool finish(Turn turn, {AssistantAnswer? answer, String error = ''}) {
    if (!turn.waiting) return false;
    turn.answer = answer;
    turn.took = (turn._asked..stop()).elapsed;
    turn.error = error;
    notifyListeners();
    return true;
  }

  /// The Knowledge entry this chat was saved as, and how many answers it
  /// had then.
  String? savedAs;
  int savedAnswers = 0;
  List<Turn> get answered => [
    for (final t in turns)
      if (t.answer != null) t,
  ];
  bool get saved => savedAs != null && savedAnswers == answered.length;

  /// The messages for [question] to [ai], after the answered ones before
  /// it. Record numbers in earlier answers are left out when the records
  /// have changed since: the same number could then mean another record.
  ///
  /// Without [prices], amounts are taken out of an earlier question and its
  /// answer when they went with prices, or to the other AI. What this AI
  /// was told without prices stays: it has it already, and a shop price it
  /// found itself is needed to talk on.
  List<Map<String, String>> messages(
    String question,
    String records, {
    required Ai ai,
    bool prices = false,
  }) {
    final before = answered;
    String told(Turn t, String text) =>
        !prices && (t.prices || t.ai != ai) ? withoutAmounts(text) : text;
    return [
      for (final t in before.skip(
        before.length > _turnsSent ? before.length - _turnsSent : 0,
      )) ...[
        {'role': 'user', 'text': told(t, t.sent)},
        {
          'role': 'assistant',
          'text': told(
            t,
            t.recordsText == records
                ? t.answer!.text
                : withoutRefs(t.answer!.text),
          ),
        },
      ],
      {'role': 'user', 'text': question},
    ];
  }
}

/// The Knowledge entry for a whole chat: every answered question with the
/// AI asked, its answer, and the records, photos and pages it used.
Map<String, dynamic> chatNote(List<Turn> turns, {required String today}) {
  final first = turns.first.question.trim().replaceAll(RegExp(r'\s+'), ' ');
  final ais = {for (final t in turns) t.ai.label};
  return {
    'kind': 'Note',
    'tarih': today,
    'title': first.length <= 120 ? first : '${first.substring(0, 119)}…',
    'system': systemOf('', first),
    'confidence': 'Unknown',
    'status': 'Settled',
    'from': ais.join(' and '),
    'src': chatSrc,
    'answer': turns.map(_turnText).join('\n\n----------\n\n'),
  };
}

String _turnText(Turn t) {
  final a = t.answer!;
  final used = readReply(a.text, t.records).used;
  return [
    'YOU ASKED ${t.ai.label.toUpperCase()}:\n${t.question.trim()}',
    '${t.ai.label.toUpperCase()} ANSWERED:\n'
        '${withoutRefs(a.text).replaceAll('**', '').trim()}',
    if (a.cut) '(The answer stopped at its length limit.)',
    if (used.isNotEmpty)
      'Your records it used:\n'
          '${used.map((r) => '- ${r.kind}: ${r.title}').join('\n')}',
    if (a.seen.isNotEmpty)
      'It looked at ${a.seen.length} photo${a.seen.length == 1 ? '' : 's'}.',
    if (a.pages.isNotEmpty)
      'Document pages it read:\n'
          '${[for (final r in t.records)
            if (a.pages[r.no] case final p?) '- ${r.title}: ${pagesText(p)}'].join('\n')}',
    if (a.sources.isNotEmpty)
      'Web pages it used:\n'
          '${a.sources.map((s) => '- ${s.title}: ${s.url}').join('\n')}',
  ].join('\n\n');
}

/// "file page 4", "file pages 4, 5, 9".
String pagesText(List<int> pages) {
  final l = [...pages]..sort();
  return '${l.length == 1 ? 'file page' : 'file pages'} ${l.join(', ')}';
}

/// "You picked 3 photos. It looked at 4, 1 could not be opened."
String photosText(Turn t) {
  final a = t.answer!;
  final picked = t.picked.length, failed = a.unopened + t.missing;
  if (picked == 0 && a.seen.isEmpty && failed == 0) return '';
  String n(int x) => '$x photo${x == 1 ? '' : 's'}';
  return [
    if (picked > 0) 'You picked ${n(picked)}.',
    'It looked at ${a.seen.isEmpty ? 'none' : n(a.seen.length)}'
        '${failed > 0 ? ', $failed could not be opened' : ''}.',
  ].join(' ');
}

/// How long an answer took, what it read and wrote, and what it cost.
String usageText(Turn t) {
  final a = t.answer!;
  final s = t.took.inSeconds;
  String k(int n) => n < 1000 ? '$n' : '${(n / 1000).round()}k';
  return [
    if (s > 0) 'Took ${s < 60 ? '$s s' : '${s ~/ 60} min ${s % 60} s'}',
    if (a.tokensRead > 0)
      '${k(a.tokensRead)} tokens read, ${k(a.tokensWritten)} written',
    if (a.cost case final c?)
      c < 0.01 ? 'under \$0.01' : 'about \$${c.toStringAsFixed(2)}',
  ].join(' · ');
}

/// The chat of each car.
final assistantChats = <String, AssistantChat>{};

typedef AskAssistant = Future<AssistantAnswer> Function({
  required Ai ai,
  required Web web,
  required String records,
  required List<Map<String, String>> messages,
  required Map<String, String> photos,
  required List<int> attached,
  required Map<String, String> documents,
});

/// Asks [ai], and only that one. Tests replace it.
AskAssistant askAssistant =
    ({
      required ai,
      required web,
      required records,
      required messages,
      required photos,
      required attached,
      required documents,
    }) async {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      return postQuestion(
        ai: ai,
        web: web,
        records: records,
        messages: messages,
        photos: photos,
        attached: attached,
        documents: documents,
        token: token ?? '',
      );
    };

/// Where the photos among [records] are, by record number, for the server
/// part to fetch when the AI looks at one. A photo he marked to leave out of
/// presentations (a plate, a face) is there only when he picked it himself;
/// a photo of a receipt also when [prices] are sent.
Map<String, String> photoLinks(
  List<BriefRecord> records, {
  Set<String> picked = const {},
  bool prices = false,
}) => {
  for (final r in records)
    if (r.source case final CarPhoto p)
      if (p.url.isNotEmpty &&
          (picked.contains(p.id) ||
              !p.leaveOut && (prices || !p.allRoles.contains('Receipt'))))
        '${r.no}': p.url,
};

/// Where the documents among [records] are, by record number, for the
/// server part to open when the AI asks for pages.
Map<String, String> documentLinks(List<BriefRecord> records) => {
  for (final r in records)
    if (r.source case final CarDoc d)
      if (d.isReadable) '${r.no}': d.url,
};

/// Sends one question to the server part.
Future<AssistantAnswer> postQuestion({
  required Ai ai,
  required Web web,
  required String records,
  required List<Map<String, String>> messages,
  Map<String, String> photos = const {},
  List<int> attached = const [],
  Map<String, String> documents = const {},
  required String token,
  http.Client? client,
}) async {
  final m = await _call(
    {
      'provider': ai.name,
      'web': web.name,
      'records': records,
      'messages': messages,
      'photos': photos,
      'attached': attached,
      'documents': documents,
    },
    token: token,
    client: client,
  );
  // The answer must come from the AI that was asked.
  if (m['provider'] != ai.name) {
    throw const AssistantException('The answer could not be read.');
  }
  final w = m['web'] is Map ? m['web'] as Map : const {};
  final p = m['photos'] is Map ? m['photos'] as Map : const {};
  final d = m['documents'] is Map ? m['documents'] as Map : const {};
  final k = m['tokens'] is Map ? m['tokens'] as Map : const {};
  final pages = <int, List<int>>{};
  for (final x in d['read'] as List? ?? const []) {
    if (x case {'no': final num no, 'page': final num page}) {
      (pages[no.toInt()] ??= []).add(page.toInt());
    }
  }
  return AssistantAnswer(
    ai,
    '${m['text'] ?? ''}',
    cut: m['cut'] == true,
    searches: (w['searches'] as num?)?.toInt() ?? 0,
    queries: [for (final q in w['queries'] as List? ?? const []) '$q'],
    sources: [
      for (final s in w['sources'] as List? ?? const [])
        if (s is Map) WebSource('${s['title']}', '${s['url']}'),
    ],
    noWeb: w['unavailable'] == true,
    seen: [
      for (final n in p['seen'] as List? ?? const [])
        if (n is num) n.toInt(),
    ],
    unopened: (p['failed'] as List? ?? const []).length,
    pages: pages,
    unopenedDocs: (d['failed'] as List? ?? const []).length,
    cost: (m['cost'] as num?)?.toDouble(),
    tokensRead: (k['read'] as num?)?.toInt() ?? 0,
    tokensWritten: (k['written'] as num?)?.toInt() ?? 0,
  );
}

/// Shows page [page] of the document at [url]: the picture, and how many
/// pages there are. The server part draws it; no AI is asked. Tests
/// replace it.
Future<(Uint8List, int)> Function(String url, int page) documentPage =
    (url, page) async {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      final m = await _call({
        'view': {'url': url, 'page': page},
      }, token: token ?? '');
      return (base64Decode('${m['image']}'), (m['count'] as num).toInt());
    };

/// One call to the server part (Firebase's callable protocol).
Future<Map> _call(
  Map<String, Object?> data, {
  required String token,
  http.Client? client,
}) async {
  final c = client ?? http.Client();
  final http.Response r;
  try {
    r = await c
        .post(
          Uri.parse(assistantUrl),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({'data': data}),
        )
        .timeout(const Duration(minutes: 5));
  } on TimeoutException {
    throw const AssistantException('No answer after 5 minutes. Try again.');
  } on http.ClientException {
    // Also what a browser reports while the server part is not there yet.
    throw const AssistantException(
      'The assistant could not be reached. Check the connection. If it was '
      'never set up, its setup is still to do.',
    );
  } finally {
    if (client == null) c.close();
  }
  Object? body;
  try {
    body = jsonDecode(utf8.decode(r.bodyBytes));
  } on FormatException {
    body = null;
  }
  if (r.statusCode == 200 && body is Map && body['result'] is Map) {
    return body['result'] as Map;
  }
  final e = body is Map ? body['error'] : null;
  if (e is Map && '${e['message'] ?? ''}'.isNotEmpty) {
    throw AssistantException(
      e['status'] == 'INTERNAL' && e['message'] == 'INTERNAL'
          ? 'Something went wrong in the assistant. Try again.'
          : '${e['message']}',
    );
  }
  throw AssistantException(
    r.statusCode == 404
        ? 'The assistant is not set up yet.'
        : 'The assistant could not answer (${r.statusCode}). Try again.',
  );
}
