// Phase 2 (ADR-2, ADR-3): source keys, fingerprints, the three-way merge,
// the reference checker and the source-key migration preview.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:carprojects/integrity.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/reimport.dart';
import 'package:carprojects/store.dart';
import 'package:carprojects/screens/import_review.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Db implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Map<String, dynamic> cost(
  int no,
  String item,
  double tutar,
  String tarih, {
  String budget = '',
  String pb = 'USD',
}) => {
  'id': 'x$no',
  'no': no,
  'item': item,
  'tutar': tutar,
  'pb': pb,
  'tarih': tarih,
  'type': 'restoration',
  if (budget.isNotEmpty) 'budget': budget,
  'src': 'xlsx',
  'row': no + 3,
};

/// An app record as an earlier import (before Phase 2) stored it.
AppRecord stored(
  Map<String, dynamic> m, [
  Map<String, dynamic> extra = const {},
]) => AppRecord(m['id'] as String, {...m, ...extra}..remove('id'));

ReimportPlan plan({
  List<Map<String, dynamic>> costs = const [],
  List<Map<String, dynamic>> budgets = const [],
  List<Map<String, dynamic>> maint = const [],
  List<Map<String, dynamic>> jobs = const [],
  List<AppRecord> appCosts = const [],
  List<AppRecord> appBudgets = const [],
  List<AppRecord> appMaint = const [],
  List<AppRecord> appJobs = const [],
}) {
  var n = 0;
  return planReimport(
    budgets: budgets,
    costs: costs,
    maint: maint,
    jobs: jobs,
    appBudgets: appBudgets,
    appCosts: appCosts,
    appMaint: appMaint,
    appJobs: appJobs,
    newId: () => 'new${++n}',
  );
}

RowPlan rowOf(ReimportPlan p, String docId) =>
    p.rows.firstWhere((r) => r.docId == docId);

void main() {
  test('keys and fingerprints', () {
    final c = cost(102, 'Mega fuse 175A x2', 10.53, '2024-10-31');
    expect(srcKeyOf(XlKind.cost, c), 'Harcamalar/No 102');
    expect(fpOf(XlKind.cost, c), '2024-10-31|10.53|USD');
    expect(
      srcKeyOf(XlKind.maint, {'item': 'Engine  Oil', 'group': 'MOTOR'}),
      'Bakım_Planı/motor/engine oil',
    );
    expect(sameValue(10, 10.0), isTrue);
    expect(sameValue(null, ''), isTrue);
    expect(sameValue(['a'], ['a']), isTrue);
  });

  test('first import into a new car: links follow the new ids', () {
    final p = plan(
      budgets: [
        {'id': 'b1', 'no': 1, 'item': 'Electrics', 'tutar': 500, 'pb': 'USD'},
      ],
      costs: [cost(1, 'Fuse', 10, '2024-10-31', budget: 'b1')],
      jobs: [
        {
          'id': 'jr1',
          'tarih': '2024-11-01',
          'title': 'Fuse box',
          'type': 'restoration',
          'lines': [
            {
              'item': 'Fuse',
              'costIds': ['x1'],
            },
          ],
        },
      ],
    );
    expect(p.rows.every((r) => r.status == RowStatus.added), isTrue);
    final (w, d) = reimportWrites(p, ReimportChoices());
    expect(d, isEmpty);
    final b = w.firstWhere((x) => x.kind == XlKind.budget);
    final c = w.firstWhere((x) => x.kind == XlKind.cost);
    final j = w.firstWhere((x) => x.kind == XlKind.job);
    expect(c.data['budget'], b.docId);
    expect((j.data['lines'] as List).first['costIds'], [c.docId]);
    expect(c.data['srcKey'], 'Harcamalar/No 1');
    // The sheet's values are written as they are: the totals cannot drift.
    for (final f in ['item', 'tutar', 'pb', 'tarih', 'type', 'no']) {
      expect(c.data[f], cost(1, 'Fuse', 10, '2024-10-31')[f]);
      expect((c.data['xl'] as Map)[f], c.data[f]);
    }
  });

  test('rows inserted, removed and reordered: every link kept (RSK-01)', () {
    final appCosts = [
      stored(cost(1, 'Bolt', 5, '2024-01-01')),
      stored(cost(2, 'Fuse', 10, '2024-02-01')),
      // A link set in the app, not in Excel.
      stored(cost(3, 'Paint', 250, '2024-03-01'), {'budget': 'b1'}),
    ];
    final appJobs = [
      AppRecord('jr1', {
        'tarih': '2024-02-02',
        'title': 'Fuse box',
        'type': 'restoration',
        'src': 'xlsx',
        'lines': [
          {
            'item': 'Fuse',
            'costIds': ['x2'],
          },
        ],
      }),
    ];
    final appMaint = [
      AppRecord('m1', {
        'item': 'Oil',
        'every': '1 year',
        'src': 'xlsx',
        'done': ['2024', '2026'], // 2026 logged in the app
      }),
      AppRecord('m2', {'item': 'Brakes', 'every': '2 years', 'src': 'xlsx'}),
    ];
    final p = plan(
      // Reordered, No 1 gone, No 4 inserted at the top.
      costs: [
        cost(4, 'Wire', 3, '2024-04-01'),
        cost(3, 'Paint', 250, '2024-03-01'),
        cost(2, 'Fuse', 10, '2024-02-01'),
      ],
      appCosts: appCosts,
      // A new row inserted at the top shifts the position ids (m1 → m2).
      maint: [
        {'id': 'm1', 'item': 'Coolant', 'every': '2 years', 'ord': 1},
        {
          'id': 'm2',
          'item': 'Oil',
          'every': '1 year',
          'ord': 2,
          'done': ['2024', '2025'],
        },
        {'id': 'm3', 'item': 'Brakes', 'every': '2 years', 'ord': 3},
      ],
      appMaint: appMaint,
      jobs: [
        {
          'id': 'jr1',
          'tarih': '2024-02-02',
          'title': 'Fuse box',
          'type': 'restoration',
          'lines': [
            {
              'item': 'Fuse',
              'costIds': ['x2'],
            },
          ],
        },
      ],
      appJobs: appJobs,
    );
    expect(rowOf(p, 'x2').status, RowStatus.same);
    expect(rowOf(p, 'jr1').status, RowStatus.same);
    expect(rowOf(p, 'x1').status, RowStatus.gone);
    expect(rowOf(p, 'new1').excel['item'], 'Wire');
    // Maintenance matched by what it is, not by position.
    expect(rowOf(p, 'm1').excel['item'], 'Oil');
    expect(rowOf(p, 'm2').excel['item'], 'Brakes');
    expect(
      p.rows.firstWhere((r) => r.excel['item'] == 'Coolant').status,
      RowStatus.added,
    );
    // The app's budget link on No 3 has no baseline: listed, not lost.
    final x3 = rowOf(p, 'x3');
    expect(x3.choices.single.field, 'budget');
    expect(x3.choices.single.kind, DiffKind.noBaseline);

    final (w, d) = reimportWrites(p, ReimportChoices());
    expect(d, isEmpty, reason: 'nothing deleted unless chosen');
    final w3 = w.firstWhere((x) => x.docId == 'x3');
    expect(w3.data.containsKey('budget'), isFalse);
    expect(w3.clear, isEmpty);
    expect((w3.data['xl'] as Map).containsKey('budget'), isFalse);
    final wm = w.firstWhere((x) => x.docId == 'm1');
    expect(wm.data['done'], ['2024', '2025', '2026']);
    final wj = w.firstWhere((x) => x.docId == 'jr1');
    expect(wj.data.containsKey('lines'), isFalse);
  });

  test('an app-only edit survives; an Excel-only edit is taken', () {
    final base = cost(7, 'Hose', 20, '2024-05-01');
    final xl = {for (final f in xlFields[XlKind.cost]!) f: base[f]};
    final p = plan(
      costs: [
        {...base, 'tutarF': '=10*2'},
      ],
      appCosts: [
        stored(base, {'item': 'Coolant hose (upper)', 'xl': xl}),
      ],
    );
    final r = rowOf(p, 'x7');
    expect(r.diffs.single.field, 'tutarF');
    expect(r.diffs.single.kind, DiffKind.fromExcel);
    final (w, _) = reimportWrites(p, ReimportChoices());
    expect(w.single.data['tutarF'], '=10*2');
    expect(w.single.data.containsKey('item'), isFalse);
  });

  test('both sides changed: a conflict, untouched until you choose', () {
    final base = cost(8, 'Clamp', 4, '2024-06-01');
    final xl = {for (final f in xlFields[XlKind.cost]!) f: base[f]};
    ReimportPlan make() => plan(
      costs: [
        {...base, 'item': 'Clamp set'},
      ],
      appCosts: [
        stored(base, {'item': 'Hose clamp', 'xl': xl}),
      ],
    );
    final p = make();
    final d = rowOf(p, 'x8').choices.single;
    expect(d.kind, DiffKind.conflict);
    expect(d.base, 'Clamp');
    var (w, _) = reimportWrites(p, ReimportChoices());
    expect(w.single.data.containsKey('item'), isFalse);
    expect(
      (w.single.data['xl'] as Map)['item'],
      'Clamp',
      reason: 'listed again',
    );
    final ch = ReimportChoices()..fields['x8/item'] = true;
    (w, _) = reimportWrites(make(), ch);
    expect(w.single.data['item'], 'Clamp set');
    expect((w.single.data['xl'] as Map)['item'], 'Clamp set');
  });

  test('no baseline: differences shown side by side, nothing assumed', () {
    final p = plan(
      costs: [cost(9, 'Relay', 7, '2024-07-01')],
      appCosts: [stored(cost(9, 'Relay (fuel pump)', 7, '2024-07-01'))],
    );
    final d = rowOf(p, 'x9').choices.single;
    expect(d.kind, DiffKind.noBaseline);
    expect(d.app, 'Relay (fuel pump)');
    expect(d.excel, 'Relay');
    final ch = ReimportChoices()..fields['x9/item'] = false;
    final (w, _) = reimportWrites(p, ch);
    expect(w.single.data.containsKey('item'), isFalse);
    expect((w.single.data['xl'] as Map)['item'], 'Relay');
  });

  test('a renumbered No is found by its fingerprint and flagged', () {
    final p = plan(
      costs: [cost(6, 'Mega fuse 175A', 10.89, '2026-10-30')],
      appCosts: [stored(cost(5, 'Mega fuse 175A', 10.89, '2026-10-30'))],
    );
    final r = rowOf(p, 'x5');
    expect(r.renumbered, isTrue);
    expect(r.srcKey, 'Harcamalar/No 6');
    expect(r.choices.single.field, 'no');
  });

  test('same No, other date or amount: asks "same record?"', () {
    ReimportPlan make() => plan(
      costs: [cost(102, 'Mega fuse 175A x2', 12.00, '2024-10-31')],
      appCosts: [stored(cost(102, 'Mega fuse 175A x2', 10.53, '2024-10-31'))],
    );
    final p = make();
    expect(rowOf(p, 'x102').status, RowStatus.uncertain);
    var (w, _) = reimportWrites(p, ReimportChoices());
    expect(w, isEmpty, reason: 'nothing written until you say');
    final r = rowOf(p, 'x102');
    final ch = ReimportChoices()
      ..pick(r, 'x102')
      ..fields[fieldKey(r, 'tutar')] = true;
    (w, _) = reimportWrites(make(), ch);
    expect(w.single.data['tutar'], 12.0);
  });

  test('gone rows: kept, deleted only when chosen and unlinked', () {
    final p = plan(appCosts: [stored(cost(1, 'Bolt', 5, '2024-01-01'))]);
    expect(rowOf(p, 'x1').status, RowStatus.gone);
    expect(reimportWrites(p, ReimportChoices()).$2, isEmpty);
    expect(reimportWrites(p, ReimportChoices()..delete.add('x1')).$2, [
      (XlKind.cost, 'x1'),
    ]);
    expect(
      linkedIds(
        costs: [
          {'budget': 'b1'},
        ],
        jobs: [
          {
            'lines': [
              {
                'costIds': ['x1'],
              },
            ],
          },
        ],
        wishes: [
          {'budget': 'b2'},
        ],
      ),
      {'b1', 'b2', 'x1'},
    );
  });

  test('a stored source key wins over the current No', () {
    // Keyed earlier as No 3; the row was then renumbered to 30 in Excel
    // and another row took No 3.
    final p = plan(
      costs: [
        cost(30, 'Paint', 250, '2024-03-01'),
        cost(3, 'Primer', 40, '2024-03-02'),
      ],
      appCosts: [
        stored(cost(3, 'Paint', 250, '2024-03-01'), {
          'srcKey': 'Harcamalar/No 3',
        }),
      ],
    );
    // No 3 now says something else: asked, not silently overwritten.
    expect(rowOf(p, 'x3').status, RowStatus.uncertain);
    expect(rowOf(p, 'x3').excel['item'], 'Primer');
  });

  group('integrity', () {
    Store store() {
      final st = Store('u', db: _Db());
      st.carsLoaded = true;
      st.cars = [
        Car('c1', {'name': 'Porsche'}),
      ];
      st.budgets['c1'] = [
        Budget('b1', {'item': 'Paint', 'src': 'xlsx', 'no': 1}),
      ];
      st.costs['c1'] = [
        Cost('x1', {
          'item': 'Fuse',
          'budget': 'b9',
          'src': 'xlsx',
          'no': 1,
          'tarih': '2024-01-01',
          'tutar': 1,
          'pb': 'USD',
        }),
        Cost('x2', {
          'item': 'Bolt',
          'src': 'xlsx',
          'no': 2,
          'srcKey': 'Harcamalar/No 2',
        }),
        Cost('r40', {'item': 'Nut', 'src': 'xlsx', 'tarih': '2024-02-01'}),
        Cost('r41', {'item': 'Nut', 'src': 'xlsx', 'tarih': '2024-02-01'}),
        Cost('a1', {'item': 'Typed in the app'}),
      ];
      st.jobs['c1'] = [
        Job('j1', {
          'title': 'Fuse box',
          'lines': [
            {
              'item': 'Fuse',
              'costIds': ['x1', 'x99'],
            },
          ],
        }),
      ];
      st.photos['c1'] = [
        CarPhoto('p1', {
          'url': 'u',
          'items': ['gone'],
        }),
      ];
      return st;
    }

    test('reference checker lists every broken link', () {
      final b = brokenLinks(store());
      expect(b.map((x) => x.link), ['budget line b9', 'cost x99', 'part gone']);
    });

    test('source-key preview: new fields only, duplicates left out', () {
      final k = previewSourceKeys(store());
      final costs = k.steps.where((s) => s.kind == XlKind.cost);
      expect(costs.map((s) => s.docId), ['x1'], reason: 'x2 has its key');
      expect(costs.single.srcKey, 'Harcamalar/No 1');
      expect(k.steps.where((s) => s.kind == XlKind.budget).single.docId, 'b1');
      expect(k.skipped.map((s) => s.$1.docId), ['r40', 'r41']);
      expect(parseStepPath(costs.single.path), ('c1', XlKind.cost, 'x1'));
    });
  });

  testWidgets('import preview lists differences and records choices', (
    t,
  ) async {
    final p = plan(
      costs: [cost(9, 'Relay', 7, '2024-07-01')],
      appCosts: [
        stored(cost(9, 'Relay (fuel pump)', 7, '2024-07-01')),
        stored(cost(1, 'Bolt', 5, '2024-01-01')),
      ],
    );
    final ch = ReimportChoices();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (c, set) => ListView(
              children: importReview(
                c,
                p,
                ch,
                (_, _) => const [],
                () => set(() {}),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.textContaining('2 to review'), findsNothing);
    expect(find.textContaining('1 to review'), findsOneWidget);
    expect(find.textContaining('no longer in Excel'), findsWidgets);
    await t.tap(find.text('Take Excel for all'));
    await t.pump();
    expect(ch.fields['x9/item'], isTrue);
  });
}
