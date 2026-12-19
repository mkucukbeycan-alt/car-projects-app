// Phase 5b (ADR-10): work packages and the reviewed duplicate combine.
import 'package:carprojects/edit.dart';
import 'package:carprojects/integrity.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/packages.dart';
import 'package:carprojects/progress.dart';
import 'package:carprojects/screens/plan_page.dart';
import 'package:carprojects/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Db implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

WishItem w(
  String id, {
  String status = 'Open',
  bool must = true,
  String budget = '',
  String parent = '',
  Map<String, dynamic> more = const {},
}) => WishItem(id, {
  'title': id,
  'status': status,
  'must': must,
  'budget': budget,
  'parent': parent,
  ...more,
});

void main() {
  test('a stored Merged status is read as Merged, not Open', () {
    final m = w('x', status: wishMerged);
    expect(m.merged, isTrue);
    expect(m.active, isFalse);
  });

  test('packages: children, any depth, countable through tasks', () {
    final wishes = [
      w('cool', budget: 'b1'),
      w('pump', parent: 'cool', status: 'Done'),
      w('thermo', parent: 'cool'),
      w('hoses', parent: 'cool', status: 'Dropped'),
      w('paint', status: 'Done'),
      w('old', status: wishMerged),
    ];
    expect(childrenOf(wishes)['cool']!.map((x) => x.id), [
      'pump',
      'thermo',
      'hoses',
    ]);
    expect(topLevel(wishes).map((x) => x.id), ['cool', 'paint']);
    // The package is a container; dropped and merged items never count.
    expect(countable(wishes).map((x) => x.id), ['pump', 'thermo', 'paint']);
    final p = carProgress(wishes);
    expect((p.done, p.total), (2, 3));
    // Jobs inside jobs, any depth (owner 2026-12-19); never into itself
    // or below itself, never into a dropped or merged item.
    expect(parentChoices(wishes[2], wishes).map((x) => x.id), [
      'cool',
      'pump',
      'paint',
    ]);
    expect(parentChoices(wishes[0], wishes).map((x) => x.id), ['paint']);
    expect(suggestPackageDone(wishes[0], childrenOf(wishes)['cool']!), isFalse);
    final allDone = [
      w('cool'),
      w('pump', parent: 'cool', status: 'Done'),
      w('hoses', parent: 'cool', status: 'Dropped'),
    ];
    expect(
      suggestPackageDone(allDone[0], childrenOf(allDone)['cool']!),
      isTrue,
    );
  });

  test('duplicates: structural only, never by wording', () {
    final wishes = [
      w('Replace AOS', budget: 'aos'),
      w('AOS Yenileme', budget: 'aos', more: {'from': 'Budget'}),
      // Same words, no shared budget line: not suggested.
      w('Replace AOS hose'),
      // Package and its task may share the line.
      w('Coolant System Yenileme', budget: 'cool'),
      w(
        'Replace water pump',
        budget: 'cool',
        parent: 'Coolant System Yenileme',
      ),
      // Reviewed as different work.
      w(
        'Rear spacers',
        budget: 'sp',
        more: {
          'distinct': ['Front spacers'],
        },
      ),
      w('Front spacers', budget: 'sp'),
    ];
    final d = duplicateCandidates(wishes);
    expect(d.length, 1);
    expect(
      (d.single.a.id, d.single.b.id, d.single.budget),
      ('Replace AOS', 'AOS Yenileme', 'aos'),
    );
  });

  test('combine keeps everything and undo restores both exactly', () {
    final keep = w(
      'k',
      more: {'note': 'Kayser AOS', 'srcKey': 'ai:1', 'from': 'ChatGPT'},
    );
    final drop = w(
      'd',
      must: true,
      budget: 'aos',
      more: {
        'title': 'AOS Yenileme',
        'note': 'Budget 2027',
        'why': 'oil smoke',
        'from': 'Budget',
        'srcKey': 'xl:Bütçe:7',
        'job': 'j1',
      },
    );
    final (k, d) = combineData(
      keep,
      WishItem('d', drop.data),
      title: 'Replace AOS',
      today: '2026-12-07',
    );
    expect(k['title'], 'Replace AOS');
    expect(k['budget'], 'aos');
    expect(k['job'], 'j1');
    expect(k['srcKey'], 'ai:1');
    expect(k['note'], contains('Kayser AOS'));
    expect(k['note'], contains('From “AOS Yenileme” (Budget, 2026-12-07)'));
    expect(k['note'], contains('oil smoke'));
    expect((k['also'] as List).single['srcKey'], 'xl:Bütçe:7');
    // The other item is kept, with its own source key for re-import.
    expect(d['status'], wishMerged);
    expect(d['mergedInto'], 'k');
    expect(d['srcKey'], 'xl:Bütçe:7');
    expect(d['note'], 'Budget 2027');
    // Undo.
    final plan = undoCombinePlan(WishItem('d', d), WishItem('k', k));
    expect(plan.ok, isTrue);
    expect(plan.conflicts, isEmpty);
    expect(plan.keep, keep.data);
    expect(plan.drop, drop.data);
    // Editor saves keep the new fields.
    final saved = carryOver(d, {'title': 'AOS Yenileme', 'status': wishMerged});
    expect(saved['mergedInto'], 'k');
    expect(saved['keepBefore'], keep.data);
  });

  test('broken package or merge links are reported', () {
    final st = Store('u', db: _Db());
    st.carsLoaded = true;
    st.cars = [
      Car('p', {'name': '997'}),
    ];
    st.wish['p'] = [
      w('a', parent: 'gone'),
      w('b', status: wishMerged, more: {'mergedInto': 'gone2'}),
    ];
    final links = brokenLinks(st).map((l) => l.link).toList();
    expect(links, containsAll(['package gone', 'merged into gone2']));
  });

  testWidgets('To do: linked budget line is not a task; package nests tasks', (
    t,
  ) async {
    final st = Store('u', db: _Db());
    st.carsLoaded = true;
    st.cars = [
      Car('p', {'name': '997', 'currency': 'USD'}),
    ];
    st.budgets['p'] = [
      Budget('aos', {'item': 'AOS Yenileme', 'tutar': 500, 'pb': 'USD'}),
      Budget('mir', {'item': 'Mirror plastics', 'tutar': 80, 'pb': 'USD'}),
    ];
    st.wish['p'] = [
      w('Replace AOS', budget: 'aos'),
      w('Coolant System Yenileme'),
      w('Replace water pump', parent: 'Coolant System Yenileme'),
      w('Old AOS', status: wishMerged, more: {'mergedInto': 'Replace AOS'}),
    ];
    await t.binding.setSurfaceSize(const Size(420, 1400));
    await t.pumpWidget(
      StoreScope(
        store: st,
        child: MaterialApp(
          home: Scaffold(body: PlanTab(car: st.cars.single)),
        ),
      ),
    );
    await t.pump();
    expect(t.takeException(), isNull);
    expect(find.text('Replace AOS'), findsOneWidget);
    expect(find.textContaining('500'), findsOneWidget); // on the work item
    expect(find.text('AOS Yenileme'), findsNothing); // not its own task
    expect(find.text('Mirror plastics'), findsOneWidget); // unlinked line
    expect(find.text('Old AOS'), findsNothing);
    expect(find.text('Coolant System Yenileme'), findsOneWidget);
    expect(find.text('Replace water pump'), findsNothing); // collapsed
    await t.tap(find.text('Coolant System Yenileme'));
    await t.pumpAndSettle();
    expect(find.text('Replace water pump'), findsOneWidget);
    // Counted in tasks (audit AUD-18-04/06, v0.21.0).
    expect(find.text('MUST DO (2 TASKS)'), findsOneWidget);
    expect(find.textContaining('1 task · 0 done'), findsOneWidget);
  });
}
