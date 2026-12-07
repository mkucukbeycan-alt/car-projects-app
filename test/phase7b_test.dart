// Phase 7b (ADR-11): progress only for an owner-defined project, by effort.
import 'package:carprojects/models.dart';
import 'package:carprojects/packages.dart';
import 'package:carprojects/progress.dart';
import 'package:carprojects/screens/cars.dart';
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
  String status = 'Planned',
  bool must = true,
  String parent = '',
  bool project = false,
  double? effort,
  num ord = 0,
}) => WishItem(id, {
  'title': id,
  'status': status,
  'must': must,
  'parent': parent,
  'project': project,
  'effort': ?effort,
  'ord': ord,
});

List<WishItem> mustang({Set<String> done = const {}}) => [
  w('Restoration', status: 'In progress', project: true),
  for (final (t, d) in [
    ('Complete current V6', 30.0),
    ('Complete ignition system', 5.0),
    ('Install battery tray', 1.0),
    ('Lower Ball Joint Replacement', 1.0),
    ('Wheel alignment', 2.0),
    ('Install exterior trim', 5.0),
  ])
    w(
      t,
      parent: 'Restoration',
      effort: d,
      status: done.contains(t) ? 'Done' : 'Planned',
    ),
];

void main() {
  test('no project, no percentage', () {
    expect(carProject([w('a'), w('b', status: 'Done')]), isNull);
  });

  test('progress is done effort over total effort', () {
    final p = carProject(mustang(done: {'Complete current V6'}))!;
    expect((p.done, p.total), (30.0, 44.0));
    expect(projectText(p), 'Restoration: 30 of 44 days done — 68%');
    // Paint 90 days done, trim 5 minutes open: over 99%.
    final paint = carProject([
      w('P', project: true, status: 'In progress'),
      w('Paint', parent: 'P', effort: 90, status: 'Done'),
      w('Trim', parent: 'P', effort: 5 / 60 / 8),
    ])!;
    expect(paint.frac, greaterThan(0.99));
    expect(projectText(paint), startsWith('P: 90 of 90'));
  });

  test('weights 3 and 1 with the heavier one done = 75%', () {
    final p = carProject([
      w('P', project: true, status: 'In progress'),
      w('a', parent: 'P', effort: 3, status: 'Done'),
      w('b', parent: 'P', effort: 1),
    ])!;
    expect(p.frac, 0.75);
  });

  test('nice-to-have, dropped and merged milestones never count; no '
      'estimate = 1 day; Work done never counts', () {
    final p = carProject([
      w('P', project: true, status: 'In progress'),
      w('a', parent: 'P', status: 'Done'),
      w('b', parent: 'P'),
      w('nice', parent: 'P', must: false, effort: 50),
      w('drop', parent: 'P', status: 'Dropped', effort: 50),
      w('merged', parent: 'P', status: wishMerged, effort: 50),
      w('outside', effort: 50, status: 'Done'),
    ])!;
    expect((p.done, p.total, p.count), (1.0, 2.0, 2));
  });

  test('a finished project shows completed, not 100%', () {
    final p = carProject([
      w('P', project: true, status: 'Done'),
      w('a', parent: 'P', status: 'Done'),
    ])!;
    expect(projectText(p), 'P: completed');
  });

  test('milestone lines are read with days, hours and bullets', () {
    expect(
      parseMilestones(
        'Complete current V6 30 days\n'
        '- Wheel alignment 2 days\n'
        '1. Trim 4 hours\n'
        '302 rebuild 10 d\n'
        'Polish\n',
      ),
      [
        ('Complete current V6', 30.0),
        ('Wheel alignment', 2.0),
        ('Trim', 0.5),
        ('302 rebuild', 10.0),
        ('Polish', null),
      ],
    );
  });

  testWidgets('garage card shows the project, the Porsche shows none', (
    t,
  ) async {
    final st = Store('u', db: _Db());
    st.carsLoaded = true;
    st.cars = [
      Car('p', {'name': '997', 'condition': 'Running'}),
      Car('m', {'name': 'Mustang', 'make': 'Ford'}),
    ];
    st.wish['p'] = [w('Replace AOS')];
    st.wish['m'] = mustang(done: {'Complete current V6'});
    await t.binding.setSurfaceSize(const Size(420, 2000));
    await t.pumpWidget(
      StoreScope(
        store: st,
        child: const MaterialApp(home: CarsPage()),
      ),
    );
    await t.pump();
    expect(t.takeException(), isNull);
    expect(find.text('Restoration: 30 of 44 days done — 68%'), findsOneWidget);
    expect(find.textContaining('%'), findsOneWidget);
  });
}
