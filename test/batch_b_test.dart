// Batch B (audit ARC-09, ARC-15): Excel re-import authority. Pure rules,
// plus integration runs of the real Store on a disposable in-memory
// Firestore (fake_cloud_firestore). No live data is touched.
import 'package:carprojects/importer.dart';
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

/// What the app holds for a row after an earlier import: the row's own
/// fields, its keys and its baseline.
Map<String, dynamic> imported(XlKind k, Map<String, dynamic> row) {
  final r = {...row}..remove('id');
  return {
    ...r,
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

void main() {
  group('ARC-09 car settings: three-way, the app wins once edited', () {
    test('edited in the app only: the app value stays, no question', () {
      final p = settingsPlan(
        {
          'faiz': .45,
          'margin': .2,
          'xlSettings': {'faiz': .40, 'margin': .2},
        },
        {'faiz': .40, 'margin': .2, 'stopaj': null},
      );
      expect(p[0].kind, SettingCase.appOnly);
      expect(p[0].needsChoice, isFalse);
      expect(p[1].kind, SettingCase.same);
      final (w, base) = settingsWrites(p, ReimportChoices());
      expect(w, isEmpty);
      expect(base, {'faiz': .40, 'margin': .2});
    });

    test('changed in Excel only: written only after you confirm', () {
      final p = settingsPlan(
        {
          'faiz': .40,
          'xlSettings': {'faiz': .40},
        },
        {'faiz': .42},
      );
      expect(p[0].kind, SettingCase.excelOnly);
      var (w, base) = settingsWrites(p, ReimportChoices());
      expect(w, isEmpty);
      expect(base.containsKey('faiz'), isFalse); // asked again next time
      (w, base) = settingsWrites(
        p,
        ReimportChoices()..fields['car/faiz'] = true,
      );
      expect(w, {'faiz': .42});
      expect(base, {'faiz': .42});
    });

    test('changed on both sides, or no baseline: you choose', () {
      expect(
        settingsPlan(
          {
            'margin': .25,
            'xlSettings': {'margin': .2},
          },
          {'margin': .3},
        )[1].kind,
        SettingCase.conflict,
      );
      expect(
        settingsPlan({'faiz': .45}, {'faiz': .40})[0].kind,
        SettingCase.conflict,
      );
      final keep = settingsWrites(
        settingsPlan({'faiz': .45}, {'faiz': .40}),
        ReimportChoices()..fields['car/faiz'] = false,
      );
      expect(keep.$1, isEmpty);
      expect(keep.$2, {'faiz': .40}); // decided: not asked again
    });

    test('withholding is not in the workbook: never changed', () {
      final p = settingsPlan({'stopaj': .15}, {'stopaj': null});
      expect(p[2].kind, SettingCase.same);
      expect(settingsWrites(p, ReimportChoices()).$1, isEmpty);
    });

    test('integration: unchanged workbook keeps the app settings', () async {
      final db = FakeFirebaseFirestore();
      final car = db.collection('users').doc(uid).collection('garage').doc('p');
      await car.set({
        'name': '997',
        'faiz': .45,
        'margin': .25,
        'stopaj': .15,
        'xlSettings': {'faiz': .40, 'margin': .2},
      });
      final st = Store(uid, db: db)..syncWait = const Duration(seconds: 1);
      st.start();
      await settleDown();
      final p = ImportPlan('Proje_997_Cabrio.xlsx')
        ..faiz = .40
        ..margin = .2;
      final r = await st.applyImport(
        p,
        st.planImport(p, 'p'),
        ReimportChoices(),
        carId: 'p',
      );
      expect(r.skipped, isEmpty);
      final d = (await car.get()).data()!;
      expect(d['faiz'], .45);
      expect(d['margin'], .25);
      expect(d['stopaj'], .15);
    });
  });

  group('ARC-09 job lines keep their cost links, never by guessing', () {
    test('a unique line keeps its link when Excel changes the lines', () {
      final m = mergeLineLinks(
        [
          {'item': 'Pump', 'tutar': 120},
          {'item': 'Labour', 'tutar': 50},
        ],
        [
          {
            'item': 'pump ',
            'tutar': 100,
            'costIds': ['c1'],
          },
        ],
      );
      expect(m.safe, isTrue);
      expect(m.lines.first['costIds'], ['c1']);
      expect(m.lines.last['costIds'], isNull);
    });

    test('repeated texts are not guessed; removed lines are listed', () {
      final m = mergeLineLinks(
        [
          {'item': 'Bolt', 'tutar': 2},
          {'item': 'Bolt', 'tutar': 3},
        ],
        [
          {
            'item': 'Bolt',
            'tutar': 2,
            'costIds': ['c1'],
          },
          {
            'item': 'Clamp',
            'costIds': ['c2'],
          },
        ],
      );
      expect(m.ambiguous, ['Bolt']);
      expect(m.lost, ['Clamp']);
      expect(m.lines.every((l) => l['costIds'] == null), isTrue);
    });

    test('a lines change that would drop links asks first', () {
      final row = {
        'id': 'y1',
        'tarih': '2025-03-01',
        'title': 'Brakes',
        'type': 'maintenance',
        'lines': [
          {'item': 'Pads', 'tutar': 80},
        ],
      };
      final app = imported(XlKind.job, row);
      app['lines'] = [
        {
          'item': 'Pads',
          'tutar': 80,
          'costIds': ['c9'],
        },
      ];
      // App linked a cost (lines changed in the app) and Excel changed:
      // conflict, as before. Now Excel only, app baseline unchanged:
      final base = {
        ...app,
        'xl': {...app['xl'] as Map},
      };
      (base['xl'] as Map)['lines'] = app['lines'];
      final p = plan(
        jobs: [
          {
            ...row,
            'lines': [
              {'item': 'Discs', 'tutar': 200},
            ],
          },
        ],
        appJobs: [AppRecord('j1', base)],
      );
      final d = p.rows.single.diffs.single;
      expect(d.field, 'lines');
      expect(d.kind, DiffKind.linksAtRisk);
      expect(d.needsChoice, isTrue);
    });
  });

  group('ARC-15 ambiguous identity and stale previews', () {
    test('several candidates: nothing written until you pick one', () {
      final row = cost(5, 'Gasket', 10, '2025-01-01');
      final a = AppRecord('a', {
        ...imported(XlKind.cost, row),
        'tutar': 11.0,
        'fp': 'other-a',
      });
      final b = AppRecord('b', {
        ...imported(XlKind.cost, row),
        'tutar': 12.0,
        'fp': 'other-b',
      });
      final p = plan(costs: [row], appCosts: [a, b]);
      final r = p.rows.single;
      expect(r.status, RowStatus.uncertain);
      expect(r.candidates.map((c) => c.docId), ['a', 'b']);
      var out = importApply(p, ReimportChoices());
      expect(out.writes, isEmpty);
      expect(out.skipped.single, contains('not decided'));
      out = importApply(p, ReimportChoices()..pick(r, 'b'));
      expect(out.writes.single.docId, 'b');
      expect(out.skipped, isEmpty);
    });

    test('a cost pointing at an undecided budget line is left out too', () {
      final bl = budget(1, 'Paint', 1000);
      final a = AppRecord('ba', {
        ...imported(XlKind.budget, bl),
        'tutar': 900.0,
        'fp': 'x',
      });
      final b = AppRecord('bb', {
        ...imported(XlKind.budget, bl),
        'tutar': 800.0,
        'fp': 'y',
      });
      final p = plan(
        budgets: [bl],
        costs: [
          cost(1, 'Paint advance', 250, '2026-10-06', budget: 'b1'),
          cost(2, 'Wax', 20, '2026-10-07'),
        ],
        appBudgets: [a, b],
      );
      var out = importApply(p, ReimportChoices(), newId: () => 'n');
      expect(out.writes.map((w) => w.data['item']), ['Wax']);
      expect(out.skipped.join(' '), contains('budget line was left out'));
      // Picked: the cost follows the record you picked.
      out = importApply(
        p,
        ReimportChoices()..pick(p.withStatus(RowStatus.uncertain).single, 'bb'),
        newId: () => 'n',
      );
      final adv = out.writes.firstWhere(
        (w) => w.data['item'] == 'Paint advance',
      );
      expect(adv.data['budget'], 'bb');
    });

    test('a record changed after the preview is left out; others go', () {
      final c1 = cost(1, 'Pump', 100, '2025-01-01');
      final c2 = cost(2, 'Hose', 10, '2025-01-02');
      final app1 = imported(XlKind.cost, c1);
      final app2 = imported(XlKind.cost, c2);
      final p = plan(
        costs: [
          {...c1, 'item': 'Fuel pump'},
          {...c2, 'item': 'Hose clamp'},
        ],
        appCosts: [AppRecord('x1', app1), AppRecord('x2', app2)],
      );
      final now = {
        'x1': {...app1, 'note': 'edited on the phone'},
        'x2': app2,
      };
      final out = importApply(
        p,
        ReimportChoices(),
        current: (k, id) => now[id],
      );
      expect(out.writes.map((w) => w.docId), ['x2']);
      expect(out.skipped.single, contains('changed since the preview'));
    });

    test('a new row whose key appeared meanwhile is not added twice', () {
      final p = plan(costs: [cost(9, 'Fuse', 5, '2025-02-02')]);
      final out = importApply(
        p,
        ReimportChoices(),
        keyTaken: (k, key) => key == 'Harcamalar/No 9',
      );
      expect(out.writes, isEmpty);
      expect(out.skipped.single, contains('added meanwhile'));
    });

    test('reordered and duplicate rows: no wrong link, no duplicate', () {
      final c1 = cost(1, 'Pump', 100, '2025-01-01');
      final c2 = cost(2, 'Hose', 10, '2025-01-02');
      final p = plan(
        costs: [c2, c1], // order changed in the sheet
        appCosts: [
          AppRecord('x1', imported(XlKind.cost, c1)),
          AppRecord('x2', imported(XlKind.cost, c2)),
        ],
      );
      expect(p.rows.every((r) => r.status == RowStatus.same), isTrue);
      expect(p.rows.map((r) => '${r.excel['item']}>${r.docId}'), [
        'Hose>x2',
        'Pump>x1',
      ]);
      // Two identical rows, two identical records: one each.
      final d = cost(3, 'Bolt', 1, '2025-01-03');
      final p2 = plan(
        costs: [d, d],
        appCosts: [
          AppRecord('d1', imported(XlKind.cost, d)),
          AppRecord('d2', imported(XlKind.cost, d)),
        ],
      );
      final out = importApply(
        p2,
        ReimportChoices()
          ..pick(p2.withStatus(RowStatus.uncertain).single, 'd1'),
      );
      expect(out.writes.map((w) => w.docId).toList()..sort(), ['d1', 'd2']);
    });

    test('integration: stale row left out, the rest imported', () async {
      final db = FakeFirebaseFirestore();
      final car = db.collection('users').doc(uid).collection('garage').doc('p');
      await car.set({'name': '997'});
      final c1 = cost(1, 'Pump', 100, '2025-01-01');
      final c2 = cost(2, 'Hose', 10, '2025-01-02');
      await car.collection('costs').doc('x1').set(imported(XlKind.cost, c1));
      await car.collection('costs').doc('x2').set(imported(XlKind.cost, c2));
      final st = Store(uid, db: db)..syncWait = const Duration(seconds: 1);
      st.start();
      await settleDown();
      final p = ImportPlan('f.xlsx');
      p.costs.addAll([
        {...c1, 'item': 'Fuel pump'},
        {...c2, 'item': 'Hose clamp'},
      ]);
      final preview = st.planImport(p, 'p');
      // Edited on another device after the preview was shown.
      await car.collection('costs').doc('x1').update({'note': 'phone edit'});
      await settleDown();
      final r = await st.applyImport(p, preview, ReimportChoices(), carId: 'p');
      expect(r.skipped.single, contains('changed since the preview'));
      final x1 = (await car.collection('costs').doc('x1').get()).data()!;
      final x2 = (await car.collection('costs').doc('x2').get()).data()!;
      expect(x1['item'], 'Pump'); // untouched
      expect(x1['note'], 'phone edit');
      expect(x2['item'], 'Hose clamp'); // unrelated row went ahead
    });
  });
}
