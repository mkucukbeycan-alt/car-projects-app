import 'package:carprojects/duplicates.dart';
import 'package:carprojects/hdate.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/record.dart';
import 'package:carprojects/store.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

Job xl(
  String id,
  String tarih,
  String title, [
  List<String> lines = const [],
]) => Job(id, {
  'tarih': tarih,
  'title': title,
  'type': 'restoration',
  'src': 'xlsx',
  'lines': [
    for (final l in lines)
      {
        'item': l,
        'costIds': ['c$l'],
      },
  ],
});

Job pasted(
  String id,
  String tarih,
  String title, {
  String note = '',
  Map<String, dynamic> more = const {},
}) => Job(id, {
  'tarih': tarih,
  'title': title,
  'type': 'restoration',
  'src': 'record',
  'from': 'ChatGPT',
  'lines': const [],
  'note': note,
  ...more,
});

void main() {
  // The 997 Work done of 2026-12-11 (owner screenshot).
  final cila = xl('x46', '2026-09-08', 'Cila ve Boya Koruma', [
    'AutoGlym Super Resin Polish',
    "Meguiar's Gold Class Carnauba Plus Paste Wax",
    'Cila Pedi',
  ]);
  final tente = xl('x42', '2026-09-07', 'Tente Koruma', [
    'Tente koruma malzeme',
  ]);
  final wax = pasted('p1', '2026-09-08', 'Final exterior wax application');
  final top = pasted(
    'p2',
    '2026-09-07',
    'Convertible fabric top treated with 303 Fabric Guard',
  );
  final polish = pasted(
    'p3',
    '2026-09-07',
    'Autoglym Super Resin Polish applied',
  );

  test('dayGap: exact days only', () {
    expect(dayGap('2026-09-07', '2026-09-08'), 1);
    expect(dayGap('2026-09-08', '2026-09-07'), 1);
    expect(dayGap('2026-09', '2026-09-07'), isNull);
    expect(dayGap('', '2026-09-07'), isNull);
  });

  test('each pasted job is paired with the Excel jobs a day or less away', () {
    final t = jobTwins([cila, wax, top, tente, polish]);
    expect(t.map((x) => x.pasted.id).toSet(), {'p1', 'p2', 'p3'});
    final byId = {for (final x in t) x.pasted.id: x};
    expect(byId['p1']!.excel.first.id, 'x46');
    expect(byId['p2']!.excel.first.id, 'x42');
    // Autoglym on 07.09 shares "autoglym super resin polish" with the
    // lines of Cila ve Boya Koruma (08.09): offered first, Tente second.
    expect(byId['p3']!.excel.map((j) => j.id), ['x46', 'x42']);
    // No shared words: the closest day wins.
    expect(byId['p1']!.excel.map((j) => j.id), ['x46', 'x42']);
    expect(byId['p2']!.excel.map((j) => j.id), ['x42', 'x46']);
  });

  test('shared words beat the closer day', () {
    final a = xl('a', '2026-09-07', 'Tente Koruma');
    final b = xl('b', '2026-09-08', 'Cila', ['AutoGlym Super Resin Polish']);
    expect(jobTwins([a, b, polish]).single.excel.first.id, 'b');
  });

  test('not offered: far apart, worked on in the app, marked not the same', () {
    expect(jobTwins([cila, pasted('p', '2026-09-12', 'Wax')]), isEmpty);
    expect(jobTwins([cila, pasted('p', '2026-09', 'Wax')]), isEmpty);
    final withLines = Job('p', {
      ...wax.data,
      'lines': [
        {'item': 'x', 'tutar': 5},
      ],
    });
    expect(jobTwins([cila, withLines]), isEmpty);
    final notSame = pasted(
      'p',
      '2026-09-08',
      'Wax',
      more: {
        'notSame': ['x46'],
      },
    );
    expect(jobTwins([cila, notSame]), isEmpty);
    // Two Excel jobs or two pasted ones are never a pair.
    expect(jobTwins([cila, xl('y', '2026-09-08', 'Other')]), isEmpty);
    expect(jobTwins([wax, pasted('q', '2026-09-08', 'Other')]), isEmpty);
  });

  test('v0.29.4: up to 3 days, or further with shared words', () {
    expect(jobTwins([cila, pasted('p', '2026-09-11', 'Wax')]), hasLength(1));
    // 20 days apart, two shared words with the Excel lines.
    expect(
      jobTwins([cila, pasted('p', '2026-09-28', 'Super Resin polish')]),
      hasLength(1),
    );
    // Month-only date, same month, shared words.
    expect(
      jobTwins([cila, pasted('p', '2026-09', 'Super Resin polish')]),
      hasLength(1),
    );
    // Over a month: not offered even with shared words.
    expect(
      jobTwins([cila, pasted('p', '2026-11-20', 'Super Resin polish')]),
      isEmpty,
    );
  });

  test('v0.29.4: a job typed in the app without costs is offered too', () {
    final typed = Job('t', {
      'tarih': '2026-09-08',
      'title': 'Waxed the car',
      'type': 'restoration',
    });
    expect(jobTwins([cila, typed]).single.excel.single.id, 'x46');
    // A job with lines but not from Excel is a counterpart.
    final withLines = Job('l', {
      'tarih': '2026-09-08',
      'title': 'Cila',
      'type': 'restoration',
      'lines': [
        {'item': 'pad', 'tutar': 5},
      ],
    });
    expect(jobTwins([withLines, typed]).single.excel.single.id, 'l');
  });

  test(
    'v0.29.4: two jobs without costs with the same words: later is copy',
    () {
      final a = pasted(
        'a',
        '2026-09-07',
        'Fabric top treated',
        more: {'ord': 1, 'from': 'ChatGPT'},
      );
      final b = pasted(
        'b',
        '2026-09-07',
        'Convertible fabric top treated with 303',
        more: {'ord': 2, 'from': 'Gemini'},
      );
      final t = jobTwins([a, b]).single;
      expect(t.pasted.id, 'b');
      expect(t.excel.single.id, 'a');
      // Different words, same day: not offered.
      expect(
        jobTwins([
          a,
          pasted('c', '2026-09-07', 'Oil change', more: {'ord': 3}),
        ]),
        isEmpty,
      );
    },
  );

  test('mergeTargets: only for jobs without costs, closest day first', () {
    expect(mergeTargets(cila, [cila, tente, wax]), isEmpty);
    expect(
      mergeTargets(wax, [
        tente,
        wax,
        cila,
        xl('far', '2025-01-01', 'Far'),
      ]).map((j) => j.id),
      ['x46', 'x42', 'far'],
    );
  });

  test('merge keeps the pasted wording and the whole pasted record', () {
    final p = pasted(
      'p9',
      '2026-09-07',
      'Autoglym Super Resin Polish applied',
      note: 'Two coats by hand.',
      more: {
        'km': 95400,
        'maint': ['m3'],
      },
    );
    final e = Job('x46', {
      ...cila.data,
      'note': 'Bought at Koçtaş.',
      'maint': ['m1'],
    });
    final u = mergeTwinUpdate(e, p);
    expect(
      u['note'],
      'Bought at Koçtaş.\n\nAlso recorded as “Autoglym Super Resin Polish '
      'applied” (ChatGPT record, 07.09.2026).\nTwo coats by hand.',
    );
    expect(u['maint'], ['m1', 'm3']);
    expect(u['km'], 95400);
    final kept = (u['mergedFrom'] as List).single as Map;
    expect(kept['id'], 'p9');
    expect(kept['title'], 'Autoglym Super Resin Polish applied');
    expect(kept['note'], 'Two coats by hand.');
    // Money, lines and title of the Excel job are never touched.
    expect(u.keys.toSet(), {'note', 'maint', 'km', 'mergedFrom'});
  });

  test('merge into a job with no note, no km to take, earlier merges kept', () {
    final e = Job('x42', {
      ...tente.data,
      'km': 95000,
      'mergedFrom': [
        {'id': 'old'},
      ],
    });
    final u = mergeTwinUpdate(e, top);
    expect(
      u['note'],
      'Also recorded as “Convertible fabric top treated with 303 Fabric '
      'Guard” (ChatGPT record, 07.09.2026).',
    );
    expect(u.containsKey('km'), isFalse);
    expect(u.containsKey('maint'), isFalse);
    expect(
      [for (final m in u['mergedFrom'] as List) (m as Map)['id']],
      ['old', 'p2'],
    );
  });

  test('paste a record leaves out jobs a day from an Excel job', () {
    final rec = RecordImport(
      build: const [],
      notes: const [],
      wish: const [],
      jobs: [
        {'tarih': '2026-09-07', 'title': 'Autoglym Super Resin Polish applied'},
        {'tarih': '2026-09-09', 'title': 'Wheels cleaned'},
        {'tarih': '2026-09-10', 'title': 'Not near Excel'},
      ],
      spares: const [],
    );
    final out = withoutKnown(
      rec,
      notes: const [],
      wish: const [],
      jobs: const [('2026-09-08', 'Cila ve Boya Koruma', true)],
      parts: const [],
      build: const [],
    );
    expect([for (final j in out.jobs) j['title']], ['Not near Excel']);
  });

  test('integration: merge moves links and removes the pasted copy', () async {
    final db = FakeFirebaseFirestore();
    final u = db.collection('users').doc('u');
    final car = u.collection('garage').doc('p');
    await car.set({'name': '997'});
    await car.collection('jobs').doc('x46').set({...cila.data});
    await car.collection('jobs').doc('p3').set({...polish.data});
    await car.collection('jobs').doc('other').set({...wax.data});
    await car.collection('wish').doc('w1').set({
      'title': 'Polish the car',
      'status': 'Done',
      'job': 'p3',
    });
    await car.collection('maint').doc('m1').set({
      'item': 'Wax',
      'doneMoved': ['2026-09-07→p3', '2025-01-01→other'],
    });
    await u.collection('library').doc('l1').set({
      'title': 'Autoglym sheet',
      'cars': ['p'],
      'jobs': ['p3'],
    });
    final st = Store('u', db: db)..syncWait = const Duration(seconds: 1);
    st.start();
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    final t = jobTwins(st.jobsOf('p')).firstWhere((x) => x.pasted.id == 'p3');
    await st.mergeJobTwin('p', t.pasted, t.excel.first);
    final jobs = await car.collection('jobs').get();
    expect(jobs.docs.map((d) => d.id).toSet(), {'x46', 'other'});
    final x = (await car.collection('jobs').doc('x46').get()).data()!;
    expect(x['note'], contains('Autoglym Super Resin Polish applied'));
    expect(x['lines'], cila.data['lines']);
    expect(((x['mergedFrom'] as List).single as Map)['id'], 'p3');
    expect(
      (await car.collection('wish').doc('w1').get()).data()!['job'],
      'x46',
    );
    expect(
      (await car.collection('maint').doc('m1').get()).data()!['doneMoved'],
      ['2026-09-07→x46', '2025-01-01→other'],
    );
    expect((await u.collection('library').doc('l1').get()).data()!['jobs'], [
      'x46',
    ]);
    final log = await car.collection('notes').get();
    expect(
      log.docs.map((d) => d['title']),
      contains(
        'Work done: “Autoglym Super Resin Polish applied” merged into '
        '“Cila ve Boya Koruma” (same job twice)',
      ),
    );

    // "Not the same job" stops offering that pair.
    final w = jobTwins(st.jobsOf('p')).single;
    await st.notJobTwin('p', w.pasted, w.excel.first);
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(
      jobTwins(st.jobsOf('p')).where((x) => x.excel.first.id == 'x46'),
      isEmpty,
    );
  });

  test(
    'integration v0.29.5: several merged into one, notes kept in order',
    () async {
      final db = FakeFirebaseFirestore();
      final u = db.collection('users').doc('u');
      final car = u.collection('garage').doc('p');
      await car.set({'name': '997'});
      await car.collection('jobs').doc('x46').set({...cila.data});
      await car.collection('jobs').doc('x42').set({...tente.data});
      await car.collection('jobs').doc('p1').set({...wax.data, 'note': 'One'});
      await car.collection('jobs').doc('p3').set({...polish.data, 'km': 95400});
      await car.collection('wish').doc('w1').set({'title': 'W', 'job': 'p1'});
      final st = Store('u', db: db)..syncWait = const Duration(seconds: 1);
      st.start();
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      Job of(String id) => st.jobsOf('p').firstWhere((j) => j.id == id);
      // x42 has lines: it is skipped, never merged away.
      await st.mergeJobsInto('p', [of('p1'), of('p3'), of('x42')], of('x46'));
      final ids = (await car.collection('jobs').get()).docs.map((d) => d.id);
      expect(ids.toSet(), {'x46', 'x42'});
      final x = (await car.collection('jobs').doc('x46').get()).data()!;
      expect(
        x['note'],
        'Also recorded as “Final exterior wax application” (ChatGPT record, '
        '08.09.2026).\nOne\n\nAlso recorded as “Autoglym Super Resin Polish '
        'applied” (ChatGPT record, 07.09.2026).',
      );
      expect(x['km'], 95400);
      expect(
        [for (final m in x['mergedFrom'] as List) (m as Map)['id']],
        ['p1', 'p3'],
      );
      expect(x['lines'], cila.data['lines']);
      expect(
        (await car.collection('wish').doc('w1').get()).data()!['job'],
        'x46',
      );
    },
  );

  test(
    'integration v0.29.5: merge into a job without costs moves the lines',
    () async {
      final db = FakeFirebaseFirestore();
      final u = db.collection('users').doc('u');
      final car = u.collection('garage').doc('p');
      await car.set({'name': '997', 'currency': 'EUR'});
      await car.collection('costs').doc('c1').set({
        'item': 'Tente koruma malzeme',
        'tutar': 1706.45,
        'pb': 'TL',
        'tarih': '2026-09-07',
        'type': 'restoration',
        'src': 'xlsx',
        'alloc': ['x42'],
      });
      await car.collection('jobs').doc('x42').set({
        'tarih': '2026-09-07',
        'title': 'Tente Koruma',
        'type': 'restoration',
        'src': 'xlsx',
        'lines': [
          {
            'item': 'Tente koruma malzeme',
            'costIds': ['c1'],
          },
        ],
      });
      await car.collection('jobs').doc('p2').set({...top.data});
      final st = Store('u', db: db)..syncWait = const Duration(seconds: 1);
      st.start();
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      Job of(String id) => st.jobsOf('p').firstWhere((j) => j.id == id);
      final why = await st.mergeJobsChosen('p', [of('x42')], of('p2'));
      expect(why, '');
      final ids = (await car.collection('jobs').get()).docs.map((d) => d.id);
      expect(ids.toList(), ['p2']);
      final p2 = (await car.collection('jobs').doc('p2').get()).data()!;
      expect(p2['title'], top.title);
      expect((p2['lines'] as List).single['costIds'], ['c1']);
      expect(p2['note'], 'Also recorded as “Tente Koruma”.');
      final kept = (p2['mergedFrom'] as List).single as Map;
      expect(kept['id'], 'x42');
      expect((kept['lines'] as List), hasLength(1));
      final c1 = (await car.collection('costs').doc('c1').get()).data()!;
      expect(c1['alloc'], ['p2']);
      expect(c1['tutar'], 1706.45);
    },
  );

  test(
    'integration v0.29.5: a job with parts can only be the one kept',
    () async {
      final db = FakeFirebaseFirestore();
      final st = Store('u', db: db);
      final withParts = Job('j', {
        'tarih': '2026-09-07',
        'title': 'Struts',
        'parts': [
          {'e': 'e1', 'act': 'fitted', 'item': 'i1'},
        ],
      });
      expect(
        await st.mergeJobsChosen('p', [withParts], top),
        contains('can only be the job kept'),
      );
    },
  );
}
