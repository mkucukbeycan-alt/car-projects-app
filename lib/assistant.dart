// The in-app assistant's line to its server part (functions/). The Claude
// and Gemini keys are only there, never in the app.
//
// Owner 2026-12-24: nothing goes to Gemini unless he picks Gemini for that
// question. So every question names its AI, there is no default, and an AI
// that fails is an error: the app never asks the other one by itself.
import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import 'ai_brief.dart';
import 'models.dart' show CarPhoto;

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
  Turn(this.ai, this.web, this.question, this.records, {String? sent})
    : sent = sent ?? question;
  bool get waiting => answer == null && error.isEmpty;
}

/// Earlier questions sent along with a new one.
const _turnsSent = 10;

/// A chat about one car. Kept while the app is open; what is worth keeping
/// goes into Knowledge, line by line, when the owner saves it.
class AssistantChat {
  final turns = <Turn>[];
  String _records = '';

  /// The messages for [question], after the answered ones before it. Record
  /// numbers in earlier answers are left out when the records have changed
  /// since: the same number could then mean another record.
  List<Map<String, String>> messages(String question, String records) {
    final same = records == _records;
    _records = records;
    final before = turns.where((t) => t.answer != null).toList();
    if (!same) {
      for (final t in before) {
        _stale.add(t);
      }
    }
    return [
      for (final t in before.skip(
        before.length > _turnsSent ? before.length - _turnsSent : 0,
      )) ...[
        {'role': 'user', 'text': t.sent},
        {
          'role': 'assistant',
          'text': _stale.contains(t)
              ? withoutRefs(t.answer!.text)
              : t.answer!.text,
        },
      ],
      {'role': 'user', 'text': question},
    ];
  }

  final _stale = <Turn>{};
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
    }) async {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      return postQuestion(
        ai: ai,
        web: web,
        records: records,
        messages: messages,
        photos: photos,
        attached: attached,
        token: token ?? '',
      );
    };

/// Where the photos among [records] are, by record number, for the server
/// part to fetch when the AI looks at one. A photo he marked to leave out of
/// presentations (a plate, a face) is there only when he picked it himself.
Map<String, String> photoLinks(
  List<BriefRecord> records, {
  Set<String> picked = const {},
}) => {
  for (final r in records)
    if (r.source case final CarPhoto p)
      if (p.url.isNotEmpty && (!p.leaveOut || picked.contains(p.id)))
        '${r.no}': p.url,
};

/// Sends one question to the server part (Firebase's callable protocol).
Future<AssistantAnswer> postQuestion({
  required Ai ai,
  required Web web,
  required String records,
  required List<Map<String, String>> messages,
  Map<String, String> photos = const {},
  List<int> attached = const [],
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
          body: jsonEncode({
            'data': {
              'provider': ai.name,
              'web': web.name,
              'records': records,
              'messages': messages,
              'photos': photos,
              'attached': attached,
            },
          }),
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
    final m = body['result'] as Map;
    // The answer must come from the AI that was asked.
    if (m['provider'] != ai.name) {
      throw const AssistantException('The answer could not be read.');
    }
    final w = m['web'] is Map ? m['web'] as Map : const {};
    final p = m['photos'] is Map ? m['photos'] as Map : const {};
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
    );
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
