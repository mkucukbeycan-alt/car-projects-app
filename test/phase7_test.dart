// Phase 7 (DEF-04, ADR-8): separate indicators and the reconciliation.
import 'package:carprojects/models.dart';
import 'package:carprojects/progress.dart';
import 'package:carprojects/reconcile.dart';
import 'package:carprojects/reimport.dart';
import 'package:flutter_test/flutter_test.dart';

WishItem w(String id, String status, {String budget = ''}) =>
    WishItem(id, {'title': id, 'status': status, 'budget': budget});

void main() {
  test('progress counts planned-work statuses only', () {
    final wishes = [
      w('paint', 'Done', budget: 'b1'),
      w('seats', 'In progress'),
      w('aos', 'Planned'),
      w('wing', 'Dropped'),
    ];
    final p = carProgress(wishes);
    expect((p.done, p.total), (1, 3));
    expect(progressText(p), '1 of 3 planned jobs completed — 33%');
  });

  test('an over-budget or unpaid budget line has no effect on progress', () {
    final wishes = [w('paint', 'Planned', budget: 'b1')];
    final over = Budget('b1', {
      'item': 'BRC paint',
      'tutar': 1000,
      'pb': 'USD',
    });
    final extra = Budget('b2', {'item': 'Spacers', 'tutar': 50, 'pb': 'USD'});
    expect(carProgress(wishes, [over, extra]).total, 1);
    expect(carProgress(wishes, [over, extra]).done, 0);
    // Only a status change moves it.
    expect(carProgress([w('paint', 'Done', budget: 'b1')], [over]).done, 1);
    expect(pricedWithoutWork(wishes, [over, extra]).map((b) => b.id), ['b2']);
  });

  test('items sharing a budget line are listed, never merged', () {
    final wishes = [
      w('Replace AOS', 'Open', budget: 'aos'),
      w('AOS Yenileme', 'Planned', budget: 'aos'),
      w('Old AOS idea', 'Dropped', budget: 'aos'),
      w('Coolant', 'Planned', budget: 'cool'),
      w('Paint', 'Done', budget: 'paint'),
      w('Paint again', 'Planned', budget: 'paint'),
    ];
    final shared = sharedBudgetLines(wishes);
    expect(shared.keys, ['aos']);
    expect(shared['aos']!.map((x) => x.id), ['Replace AOS', 'AOS Yenileme']);
    final q = reviewQueue(
      wishes: wishes,
      maint: const [],
      budgets: const [],
      unlinkedPurchases: 0,
    );
    expect(q['Possible duplicate planned work (same budget line)'], 1);
  });

  test('outstanding work counts active items, must and nice apart', () {
    WishItem m(String id, String st, bool must) =>
        WishItem(id, {'title': id, 'status': st, 'must': must});
    expect(
      outstandingText([
        m('a', 'Open', true),
        m('b', 'In progress', true),
        m('c', 'Planned', false),
        m('d', 'Done', true),
        m('e', 'Dropped', false),
      ]),
      '2 must do · 1 on the wishlist · 1 in progress',
    );
    expect(
      outstandingText([m('d', 'Done', true)]),
      'No outstanding work recorded',
    );
  });

  RowPlan row(
    RowStatus s, {
    Map<String, dynamic> excel = const {},
    Map<String, dynamic>? app,
    List<FieldDiff> diffs = const [],
  }) => RowPlan(
    kind: XlKind.cost,
    status: s,
    inId: 'x',
    docId: 'x',
    excel: excel,
    app: app,
    diffs: diffs,
    srcKey: 'Harcamalar/102',
    fp: '',
  );

  test('each source row is imported, transformed, conflicting or omitted', () {
    final ex = {'no': 102, 'item': 'Mega fuse 175A x2', 'tutar': 10.53};
    final rows = reconcile(
      ReimportPlan([
        row(RowStatus.same, excel: ex, app: ex),
        row(RowStatus.same, excel: ex, app: {...ex, 'item': 'Mega fuse 175A'}),
        row(
          RowStatus.matched,
          excel: ex,
          app: {...ex, 'tutar': 11},
          diffs: [const FieldDiff('tutar', 11, 10.53, 10, DiffKind.conflict)],
        ),
        row(RowStatus.added, excel: ex),
        row(RowStatus.gone, app: ex),
        row(RowStatus.uncertain, excel: ex, app: ex),
      ]),
    );
    expect(
      [for (final r in rows) r.state],
      [
        RecState.imported,
        RecState.transformed,
        RecState.conflicting,
        RecState.omitted,
        RecState.appOnly,
        RecState.conflicting,
      ],
    );
    expect(rows[0].label, 'No 102 · Mega fuse 175A x2');
    expect(
      rows[1].detail.single,
      contains('Excel Mega fuse 175A x2 → app Mega fuse 175A'),
    );
    final text = reconcileText(
      car: '997',
      file: 'Proje_997_Cabrio.xlsx',
      today: '2026-12-07',
      rows: rows,
      queue: {'Older maintenance ticks not yet Work done': 3},
      aiRecords: {'Build sheet': 101},
    );
    expect(text, contains('| Harcamalar (costs) | 1 | 1 | 2 | 1 | 1 |'));
    expect(text, contains('## Conflicting (2)'));
    expect(text, contains('- Build sheet: 101'));
  });

  test('rounding to 4 decimals is not a change', () {
    final ex = {'no': 27, 'item': 'Fren padi sensörü', 'tutar': 27.62973};
    final rows = reconcile(
      ReimportPlan([
        row(RowStatus.same, excel: ex, app: {...ex, 'tutar': 27.6297}),
        row(RowStatus.same, excel: ex, app: {...ex, 'tutar': 27.63}),
      ]),
    );
    expect(rows[0].state, RecState.imported);
    expect(rows[1].state, RecState.transformed);
    expect(rows[1].detail.single, 'tutar: Excel 27.6297 → app 27.63');
  });
}
