// Batch B corrections (board decision on v0.20.0, BB-01..BB-05). Pure
// rules plus integration runs of the real Store on a disposable in-memory
// Firestore (fake_cloud_firestore). No live data is touched.
//
// fake_cloud_firestore runs transactions without isolation, so these runs
// prove the checks and the order of work, not Firestore's concurrency
// guarantees: that stays an emulator check (register BB-V1).
import 'package:carprojects/importer.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:carprojects/reimport.dart';
import 'package:carprojects/store.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> cost(
  int no,
  String item,
  double tutar,
  String tarih, {
  String budget = '',
}) => {
  'id': 'x$no',
  'no': no,
  'item': item,
  'tutar': tutar,
  'pb': 'USD',
  'tarih': tarih,
  'type': 'restoration',
  if (budget.isNotEmpty) 'budget': budget,
  'src': 'xlsx',
};

Map<String, dynamic> budget(int no, String item, double tutar) => {
  'id': 'b$no',
  'no': no,
  'item': item,
  'tutar': tutar,
  'pb': 'USD',
  'src': 'xlsx',
};

Map<String, dynamic> job(String id, String title, List<Map> lines) => {
  'id': id,
  'tarih': '2025-03-01',
  'title': title,
  'type': 'maintenance',
  'lines': lines,
};

/// What the app holds for a row after an earlier import.
Map<String, dynamic> imported(XlKind k, Map<String, dynamic> row) {
  final r = {...row}..remove('id');
  return {
    ...r,
    'src': 'xlsx',
    'srcKey': srcKeyOf(k, row),
    'fp': fpOf(k, row),
    'xl': {for (final f in xlFields[k]!) f: row[f]},
  };
}

ReimportPlan plan({
  List<Map<String, dynamic>> costs = const [],
  List<Map<String, dynamic>> budgets = const [],
  List<Map<String, dynamic>> jobs = const [],
  List<AppRecord> appCosts = const [],
  List<AppRecord> appBudgets = const [],
  List<AppRecord> appJobs = const [],
}) {
  var n = 0;
  return planReimport(
    budgets: budgets,
    costs: costs,
    maint: const [],
    jobs: jobs,
    appBudgets: appBudgets,
    appCosts: appCosts,
    appMaint: const [],
    appJobs: appJobs,
    newId: () => 'new${++n}',
  );
}

const uid = 'u';

Future<void> settleDown() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

DocumentRefs garage(FakeFirebaseFirestore db, String car) =>
    DocumentRefs(db, car);

class DocumentRefs {
  final FakeFirebaseFirestore db;
  final String car;
  DocumentRefs(this.db, this.car);
  DocumentReference<Map<String, dynamic>> get carRef =>
      db.collection('users').doc(uid).collection('garage').doc(car);
  CollectionReference<Map<String, dynamic>> get costs =>
      carRef.collection('costs');
  CollectionReference<Map<String, dynamic>> get budget =>
      carRef.collection('budget');
  CollectionReference<Map<String, dynamic>> get jobs =>
      carRef.collection('jobs');
}

void main() {
  group('BB-01 the settings you reviewed are the settings written', () {
    // Reviewed: faiz changed in Excel only (0.40 -> 0.42), you took Excel.
    List<SettingPlan> reviewed() => settingsPlan(
      {
        'faiz': .40,
        'xlSettings': {'faiz': .40},
      },
      {'faiz': .42},
    );
    final take = ReimportChoices()..fields['car/faiz'] = true;

    test('car unchanged since the preview: exactly what you confirmed', () {
      final (w, base, stale) = settingsApply(reviewed(), {
        'faiz': .40,
        'xlSettings': {'faiz': .40},
      }, take);
      expect(w, {'faiz': .42});
      expect(base, {'faiz': .42});
      expect(stale, isEmpty);
    });

    test('value changed on another device after the preview: left out', () {
      final (w, base, stale) = settingsApply(reviewed(), {
        'faiz': .45,
        'xlSettings': {'faiz': .40},
      }, take);
      expect(w, isEmpty, reason: '0.45 is not overwritten with 0.42');
      expect(base, isEmpty, reason: 'asked again next time');
      expect(stale, ['faiz']);
    });

    test('baseline changed (another import ran) after the preview', () {
      final (w, _, stale) = settingsApply(reviewed(), {
        'faiz': .40,
        'xlSettings': {'faiz': .41},
      }, take);
      expect(w, isEmpty);
      expect(stale, ['faiz']);
    });

    test('integration: a change between preview and import survives', () async {
      final db = FakeFirebaseFirestore();
      final g = garage(db, 'p');
      await g.carRef.set({
        'name': '997',
        'faiz': .40,
        'margin': .2,
        'xlSettings': {'faiz': .40, 'margin': .2},
      });
      final st = Store(uid, db: db)..syncWait = const Duration(seconds: 1);
      st.serverGet = (q) => q.get();
      st.start();
      await settleDown();
      final p = ImportPlan('Proje_997_Cabrio.xlsx')
        ..faiz = .42
        ..margin = .25;
      final preview = st.planImport(p, 'p');
      final settings = st.settingsPlanFor(p, st.car('p'));
      final ch = ReimportChoices()
        ..fields['car/faiz'] = true
        ..fields['car/margin'] = true;
      // Another device sets faiz after the preview was shown.
      await g.carRef.update({'faiz': .45});
      await settleDown();
      final r = await st.applyImport(
        p,
        preview,
        ch,
        carId: 'p',
        settings: settings,
      );
      final d = (await g.carRef.get()).data()!;
      expect(d['faiz'], .45, reason: 'not overwritten');
      expect(d['margin'], .25, reason: 'unchanged one goes ahead');
      expect((d['xlSettings'] as Map)['faiz'], .40);
      expect((d['xlSettings'] as Map)['margin'], .25);
      expect(r.skipped.single, contains('Car setting faiz'));
    });
  });

  group('BB-02 candidate choices belong to one row and one record', () {
    // Three app records share No 5; the sheet has two rows No 5, none of
    // them saying exactly the same: row 1 may be A, B or C, row 2 B or C.
    final r1 = cost(5, 'Gasket', 14, '2025-01-01');
    final r2 = {...cost(5, 'Gasket set', 15, '2025-01-01'), 'id': 'r9'};
    List<AppRecord> app() => [
      AppRecord(
        'A',
        imported(XlKind.cost, cost(5, 'Gasket', 11, '2025-01-01')),
      ),
      AppRecord(
        'B',
        imported(XlKind.cost, cost(5, 'Gasket', 12, '2025-01-01')),
      ),
      AppRecord(
        'C',
        imported(XlKind.cost, cost(5, 'Gasket', 13, '2025-01-01')),
      ),
    ];
    ReimportPlan make() => plan(costs: [r1, r2], appCosts: app());

    test('the overlap is real: both rows are offered B and C', () {
      final u = make().withStatus(RowStatus.uncertain).toList();
      expect(u.length, 2);
      expect(u[0].candidates.map((c) => c.docId), ['A', 'B', 'C']);
      expect(u[1].candidates.map((c) => c.docId), ['B', 'C']);
      expect(u[0].rowId, isNot(u[1].rowId));
    });

    test('picking C for row 1 does not decide row 2', () {
      final p = make();
      final u = p.withStatus(RowStatus.uncertain).toList();
      final out = importApply(p, ReimportChoices()..pick(u[0], 'C'));
      expect(out.writes.map((w) => w.docId), ['C']);
      expect(out.writes.single.data['tutar'], 14.0, reason: "row 1's text");
      expect(out.skipped.single, contains('not decided'));
    });

    test('the same record picked for both rows: neither is written', () {
      final p = make();
      final u = p.withStatus(RowStatus.uncertain).toList();
      final out = importApply(
        p,
        ReimportChoices()
          ..pick(u[0], 'C')
          ..pick(u[1], 'C'),
      );
      expect(out.writes, isEmpty);
      expect(out.skipped.length, 2);
      expect(out.skipped.join(' '), contains('picked for another row too'));
    });

    test('one record each: both written, each to its own record', () {
      final p = make();
      final u = p.withStatus(RowStatus.uncertain).toList();
      final out = importApply(
        p,
        ReimportChoices()
          ..pick(u[0], 'C')
          ..pick(u[1], 'B'),
      );
      expect(
        {for (final w in out.writes) w.docId: w.data['tutar']},
        {'C': 14.0, 'B': 15.0},
      );
      expect(out.skipped, isEmpty);
    });

    test('a field choice for one row does not apply to the other', () {
      final u = make().withStatus(RowStatus.uncertain).toList();
      final c1 = u[0].candidates.firstWhere((c) => c.docId == 'C');
      final c2 = u[1].candidates.firstWhere((c) => c.docId == 'C');
      expect(fieldKey(c1, 'item'), isNot(fieldKey(c2, 'item')));
    });

    test('a pick outside the row\'s candidates or already matched', () {
      final p = make();
      final u = p.withStatus(RowStatus.uncertain).toList();
      var out = importApply(p, ReimportChoices()..pick(u[1], 'A'));
      expect(out.writes, isEmpty);
      expect(out.skipped.join(' '), contains('not one this row could be'));
      // D is matched to its own row; picking it for another row is refused.
      final d = cost(7, 'Bolt', 1, '2025-01-02');
      final p2 = plan(
        costs: [r1, d],
        appCosts: [
          app()[0],
          app()[1],
          AppRecord('D', imported(XlKind.cost, d)),
        ],
      );
      final row = p2.withStatus(RowStatus.uncertain).single;
      out = importApply(p2, ReimportChoices()..pick(row, 'D'));
      expect(out.writes.map((w) => w.docId), ['D']);
      expect(out.skipped.single, contains('not one this row could be'));
    });
  });

  group('BB-03 app-kept job line links are never redirected', () {
    // Excel row No 5 may be A or B; you pick B. A job line the app linked
    // to cost A (by hand) must still name A afterwards.
    final row = cost(5, 'Gasket', 14, '2025-01-01');
    final a = AppRecord(
      'A',
      imported(XlKind.cost, cost(5, 'Gasket', 11, '2025-01-01')),
    );
    final b = AppRecord(
      'B',
      imported(XlKind.cost, cost(5, 'Gasket', 12, '2025-01-01')),
    );

    test('a link carried over from the app keeps its record', () {
      final old = job('jm1', 'Oil service', [
        {'item': 'Oil'},
      ]);
      final appJob = imported(XlKind.job, old)
        ..['lines'] = [
          {
            'item': 'Oil',
            'costIds': ['A'],
          },
        ];
      final p = plan(
        costs: [row],
        jobs: [
          job('jm1', 'Oil service', [
            {'item': 'Oil'},
            {'item': 'Filter'},
          ]),
        ],
        appCosts: [a, b],
        appJobs: [AppRecord('J', appJob)],
      );
      final u = p.withStatus(RowStatus.uncertain).single;
      final j = p.rows.firstWhere((r) => r.kind == XlKind.job);
      final out = importApply(
        p,
        ReimportChoices()
          ..pick(u, 'B')
          ..fields[fieldKey(j, 'lines')] = true,
      );
      final w = out.writes.firstWhere((w) => w.kind == XlKind.job);
      final lines = w.data['lines'] as List;
      expect(lines.first['costIds'], ['A'], reason: 'the app link stays');
      expect(lines.length, 2);
      expect(w.deps, isEmpty, reason: 'no sheet link to check');
      expect(out.skipped, isEmpty);
    });

    test('a link the sheet makes follows the record you picked', () {
      final p = plan(
        costs: [row],
        jobs: [
          job('jm2', 'Gasket job', [
            {
              'item': 'Gasket',
              'costIds': ['x5'],
            },
          ]),
        ],
        appCosts: [a, b],
      );
      final u = p.withStatus(RowStatus.uncertain).single;
      final out = importApply(p, ReimportChoices()..pick(u, 'B'));
      final w = out.writes.firstWhere((w) => w.kind == XlKind.job);
      expect((w.data['lines'] as List).single['costIds'], ['B']);
      expect(w.deps, {'cost/B'});
    });
  });

  group('BB-05 removing cost links needs its own acknowledgment', () {
    final row = job('y1', 'Brakes', [
      {'item': 'Pads', 'tutar': 80},
    ]);
    ReimportPlan make() {
      final app = imported(XlKind.job, row);
      final linked = [
        {
          'item': 'Pads',
          'tutar': 80,
          'costIds': ['c9'],
        },
      ];
      app['lines'] = linked;
      (app['xl'] as Map)['lines'] = linked;
      return plan(
        jobs: [
          {
            ...row,
            'lines': [
              {'item': 'Discs', 'tutar': 200},
            ],
          },
        ],
        appJobs: [AppRecord('j1', app)],
      );
    }

    test('"Take Excel" alone keeps the lines and says why', () {
      final p = make();
      final r = p.rows.single;
      expect(r.diffs.single.kind, DiffKind.linksAtRisk);
      final out = importApply(
        p,
        ReimportChoices()..fields[fieldKey(r, 'lines')] = true,
      );
      final w = out.writes.single;
      expect(w.data.containsKey('lines'), isFalse);
      expect(
        (w.data['xl'] as Map)['lines'],
        (r.app!['xl'] as Map)['lines'],
        reason: 'baseline unchanged: asked again next time',
      );
      expect(out.skipped.single, contains('lines not updated'));
    });

    test('with the separate acknowledgment the lines are taken', () {
      final p = make();
      final r = p.rows.single;
      final k = fieldKey(r, 'lines');
      final out = importApply(
        p,
        ReimportChoices()
          ..fields[k] = true
          ..linksAck.add(k),
      );
      final lines = out.writes.single.data['lines'] as List;
      expect(lines.single['item'], 'Discs');
      expect(out.skipped, isEmpty);
    });

    test('a conflict that would drop links needs it as well', () {
      // No baseline: the lines differ and the app's line is linked.
      final app = imported(XlKind.job, row)..remove('xl');
      app['lines'] = [
        {
          'item': 'Pads',
          'costIds': ['c9'],
        },
      ];
      final p = plan(
        jobs: [
          {
            ...row,
            'lines': [
              {'item': 'Discs'},
            ],
          },
        ],
        appJobs: [AppRecord('j1', app)],
      );
      final r = p.rows.single;
      expect(r.diffs.single.kind, DiffKind.noBaseline);
      final out = importApply(
        p,
        ReimportChoices()..fields[fieldKey(r, 'lines')] = true,
      );
      expect(out.writes.single.data.containsKey('lines'), isFalse);
    });
  });

  group('BB-04 checked against the server, written only if unchanged', () {
    Future<(FakeFirebaseFirestore, DocumentRefs, Store)> setUpCar() async {
      final db = FakeFirebaseFirestore();
      final g = garage(db, 'p');
      await g.carRef.set({'name': '997'});
      final b1 = budget(1, 'Paint', 1000);
      await g.budget.doc('b1').set(imported(XlKind.budget, b1));
      final c2 = cost(2, 'Hose', 10, '2025-01-02');
      await g.costs.doc('x2').set(imported(XlKind.cost, c2));
      final st = Store(uid, db: db)..syncWait = const Duration(seconds: 1);
      st.serverGet = (q) => q.get();
      st.start();
      await settleDown();
      return (db, g, st);
    }

    ImportPlan sheet() => ImportPlan('f.xlsx')
      ..budgets.add(budget(1, 'Paint', 1200))
      ..costs.addAll([
        cost(3, 'Paint advance', 250, '2026-10-06', budget: 'b1'),
        {...cost(2, 'Hose clamp', 10, '2025-01-02')},
      ]);

    test('server cannot be read: nothing written, all kept', () async {
      final (_, g, st) = await setUpCar();
      st.serverGet = (q) => Future.error(StateError('offline'));
      final p = sheet();
      final r = await st.applyImport(
        p,
        st.planImport(p, 'p'),
        ReimportChoices(),
        carId: 'p',
      );
      expect(r.written, 0);
      expect(r.skipped.single, contains('could not be checked'));
      expect((await g.budget.doc('b1').get()).data()!['tutar'], 1000);
      expect((await g.costs.doc('x2').get()).data()!['item'], 'Hose');
      expect((await g.costs.get()).docs.length, 1, reason: 'nothing added');
    });

    test('changed after the check: left out with what depends on it', () async {
      final (_, g, st) = await setUpCar();
      final p = sheet();
      final preview = st.planImport(p, 'p');
      // Edited on another device after the check, before the writes.
      st.beforeImportWrite = () => g.budget.doc('b1').update({'note': 'x'});
      final r = await st.applyImport(p, preview, ReimportChoices(), carId: 'p');
      final b1 = (await g.budget.doc('b1').get()).data()!;
      expect(b1['tutar'], 1000, reason: 'not overwritten');
      expect(b1['note'], 'x');
      final costs = {
        for (final d in (await g.costs.get()).docs) d.id: d.data(),
      };
      expect(costs.length, 1, reason: 'the advance on b1 was left out');
      expect(costs['x2']!['item'], 'Hose clamp', reason: 'unrelated: written');
      expect(r.skipped.join(' '), contains('changed while importing'));
      expect(r.skipped.join(' '), contains('a record it links to was left'));
    });

    test('checks use the server, not this device\'s copy', () async {
      final (db, g, st) = await setUpCar();
      final p = sheet();
      final preview = st.planImport(p, 'p');
      // A second store that never loaded anything: its device copy is
      // empty, so only a server read can find the records and links.
      final cold = Store(uid, db: db)..syncWait = const Duration(seconds: 1);
      cold.serverGet = (q) => q.get();
      final r = await cold.applyImport(
        p,
        preview,
        ReimportChoices(),
        carId: 'p',
        settings: const [],
      );
      expect(r.skipped, isEmpty);
      expect((await g.budget.doc('b1').get()).data()!['tutar'], 1200);
      expect((await g.costs.get()).docs.length, 2);
    });

    test(
      'a link made on the server after the preview stops a delete',
      () async {
        final (db, g, st) = await setUpCar();
        final p = ImportPlan('f.xlsx')..budgets.add(budget(1, 'Paint', 1000));
        final preview = st.planImport(p, 'p'); // x2 is gone from the sheet
        final gone = preview.withStatus(RowStatus.gone).single;
        expect(gone.docId, 'x2');
        await db.collection('users').doc(uid).collection('inventory').add({
          'name': 'Hose',
          'costCar': 'p',
          'cost': 'x2',
        });
        final cold = Store(uid, db: db)..syncWait = const Duration(seconds: 1);
        cold.serverGet = (q) => q.get();
        final r = await cold.applyImport(
          p,
          preview,
          ReimportChoices()..delete.add('x2'),
          carId: 'p',
          settings: const [],
        );
        expect(r.keptLinked, 1);
        expect((await g.costs.doc('x2').get()).exists, isTrue);
      },
    );

    test(
      'a key added on the server after the preview is not added twice',
      () async {
        final (_, g, st) = await setUpCar();
        final p = ImportPlan('f.xlsx')
          ..costs.add(cost(9, 'Fuse', 5, '2025-02-02'));
        final preview = st.planImport(p, 'p');
        await g.costs
            .doc('other')
            .set(imported(XlKind.cost, cost(9, 'Fuse', 5, '2025-02-02')));
        final r = await st.applyImport(
          p,
          preview,
          ReimportChoices(),
          carId: 'p',
        );
        expect(r.skipped.single, contains('added meanwhile'));
        expect((await g.costs.get()).docs.length, 2);
      },
    );
  });
}
