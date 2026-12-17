// Work done lines linked to ledger costs (owner 2026-12-17, Mustang
// "Underbody coating"): a line left without a name but linked to two
// costs was dropped on Save, links and all, without a word. It now takes
// the costs' name; and a cost already used by another Work done says
// which one, in the picker and when a save is refused.
// SHOTS=1 flutter test --update-goldens test/job_linked_costs_test.dart
import 'package:carprojects/allocation.dart';
import 'package:carprojects/screens/jobs.dart' show JobEditor;
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'parts_first_test.dart' show loadFonts, shots;
import 'stage3_test.dart' show carDoc, garage, settleDown;

const _name = 'Pütür boya sprey / antipas vb.';

Future<void> _shot(WidgetTester t, String name) async {
  if (!shots) return;
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('shots/linked-costs/$name.png'),
  );
}

Future<Store> _mustang({Map<String, dynamic>? otherJob}) async {
  final (db, st) = await garage();
  final costs = carDoc(db, 'm').collection('costs');
  await costs.doc('c1').set({
    'item': _name,
    'tutar': 3500,
    'pb': 'TL',
    'tarih': '2025-02-25',
  });
  await costs.doc('c2').set({
    'item': _name,
    'tutar': 2500,
    'pb': 'TL',
    'tarih': '2025-01-14',
  });
  await carDoc(db, 'm').collection('jobs').doc('under').set({
    'tarih': '2026-07-30',
    'title': 'Underbody coating',
    'type': 'restoration',
    'note': 'Reported completed by 2026-07-30',
    'lines': <Map<String, dynamic>>[],
  });
  if (otherJob != null) {
    await carDoc(db, 'm').collection('jobs').doc('other').set(otherJob);
  }
  await settleDown();
  return st;
}

Future<void> _open(WidgetTester t, Store st) async {
  await t.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
      home: StoreScope(
        store: st,
        child: JobEditor(
          car: st.car('m')!,
          job: st.jobsOf('m').firstWhere((j) => j.id == 'under'),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> _linkBoth(WidgetTester t) async {
  final add = find.text('Add line');
  await t.scrollUntilVisible(
    add,
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await t.pumpAndSettle();
  await t.tap(add);
  await t.pumpAndSettle();
  final menu = find.byTooltip('Line').last;
  await t.ensureVisible(menu);
  await t.pumpAndSettle();
  await t.tap(menu);
  await t.pumpAndSettle();
  await t.tap(find.text('Link expenses…'));
  await t.pumpAndSettle();
}

void main() {
  test('a line with no name takes the name of its linked costs', () {
    expect(lineNameFor(' Labour ', ['x']), 'Labour');
    expect(lineNameFor('', [_name, _name]), _name);
    expect(lineNameFor('  ', ['Paint', 'Wax', 'Paint']), 'Paint + 1 more');
    expect(lineNameFor('', const []), isNull);
    expect(lineNameFor('', ['', ' ']), isNull);
  });

  testWidgets('two costs linked to an unnamed line are saved', (t) async {
    if (shots) await t.runAsync(loadFonts);
    t.view.physicalSize = const Size(1236, 2700);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    late Store st;
    await t.runAsync(() async => st = await _mustang());
    await _open(t, st);
    await _linkBoth(t);
    await t.tap(find.text(_name).first);
    await t.tap(find.text(_name).last);
    await t.pumpAndSettle();
    await _shot(t, '1-pick-both');
    await t.tap(find.text('Done (2)'));
    await t.pumpAndSettle();
    // Both costs share a name: the line takes it, as on Save.
    expect(
      find.widgetWithText(TextField, _name),
      findsOneWidget,
      reason: 'the empty "Part or work" is filled from the costs',
    );
    await t.ensureVisible(find.textContaining('Total'));
    await t.pumpAndSettle();
    await _shot(t, '2-line-named');
    await t.tap(find.text('Save'));
    await t.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      await settleDown();
    });
    await t.pumpAndSettle();
    final j = st.jobsOf('m').firstWhere((j) => j.id == 'under');
    expect(j.lines, hasLength(1));
    expect(j.lines.single.item, _name);
    expect(j.lines.single.costIds, unorderedEquals(['c1', 'c2']));
  });

  testWidgets('a name cleared by hand still keeps the links', (t) async {
    t.view.physicalSize = const Size(1236, 3600);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    late Store st;
    await t.runAsync(() async => st = await _mustang());
    await _open(t, st);
    await _linkBoth(t);
    await t.tap(find.text(_name).first);
    await t.tap(find.text(_name).last);
    await t.pumpAndSettle();
    await t.tap(find.text('Done (2)'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, _name), '');
    await t.pumpAndSettle();
    await t.tap(find.text('Save'));
    await t.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      await settleDown();
    });
    await t.pumpAndSettle();
    final j = st.jobsOf('m').firstWhere((j) => j.id == 'under');
    expect(j.lines.single.item, _name);
    expect(j.lines.single.costIds, hasLength(2));
  });

  testWidgets('a cost used by another Work done names it', (t) async {
    if (shots) await t.runAsync(loadFonts);
    t.view.physicalSize = const Size(1236, 2700);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    late Store st;
    await t.runAsync(
      () async => st = await _mustang(
        otherJob: {
          'tarih': '2025-02-25',
          'title': 'Wheel arches',
          'type': 'restoration',
          'lines': [
            {
              'item': 'Spray',
              'costIds': ['c1'],
            },
          ],
        },
      ),
    );
    await _open(t, st);
    await _linkBoth(t);
    expect(
      find.textContaining('used in full by “Wheel arches”'),
      findsOneWidget,
    );
    await _shot(t, '3-used-elsewhere');
  });

  test('a refused save names the Work done that uses the cost', () async {
    final st = await _mustang(
      otherJob: {
        'tarih': '2025-02-25',
        'title': 'Wheel arches',
        'type': 'restoration',
        'lines': [
          {
            'item': 'Spray',
            'costIds': ['c1'],
          },
        ],
      },
    );
    final under = st.jobsOf('m').firstWhere((j) => j.id == 'under');
    final r = await st.saveJobAllocated('m', {
      ...under.data,
      'lines': [
        {
          'item': _name,
          'costIds': ['c1'],
        },
      ],
    }, id: 'under');
    expect(r.ok, isFalse);
    expect(r.message, contains('already shared out to “Wheel arches”'));
  });
}
