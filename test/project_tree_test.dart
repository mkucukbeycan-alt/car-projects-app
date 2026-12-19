// Projects as a tree of jobs with a timeline (owner 2026-12-19): several
// projects per car, jobs inside jobs at any depth, "Waits for" and days
// lay out the bars, open jobs moved into a project in one go. With
// SHOTS=1 it writes screenshots:
// SHOTS=1 flutter test --update-goldens test/project_tree_test.dart
import 'dart:io';

import 'package:carprojects/models.dart';
import 'package:carprojects/packages.dart';
import 'package:carprojects/screens/project_tree.dart';
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'parts_first_test.dart' show loadFonts;
import 'stage3_test.dart' show carDoc, garage, settleDown;

final shots = Platform.environment['SHOTS'] == '1';

Future<void> shot(WidgetTester t, String name) async {
  if (!shots) return;
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('shots/project_tree/$name.png'),
  );
}

WishItem w(
  String id, {
  String parent = '',
  String status = 'Open',
  bool must = true,
  bool project = false,
  double? effort,
  List<String> waits = const [],
  int ord = 0,
}) => WishItem(id, {
  'title': id,
  'parent': parent,
  'status': status,
  'must': must,
  'need': must ? 'must' : 'wish',
  'project': project,
  'effort': ?effort,
  'waitFor': [
    for (final x in waits) {'kind': 'wish', 'id': x},
  ],
  'ord': ord,
});

/// The Mustang as it should end up: Restoration > V6 > ignition, cooling,
/// battery tray, battery (waits for the tray); Final assembly waits for the
/// V6; a V8 conversion project later; power steering outside projects.
List<WishItem> mustang() => [
  w('Restoration', project: true, status: 'In progress', ord: 100),
  w('V6', parent: 'Restoration', status: 'In progress', ord: 1),
  w('Ignition', parent: 'V6', effort: 3, ord: 2),
  w('Cooling', parent: 'V6', effort: 4, waits: ['Ignition'], ord: 3),
  w('Battery tray', parent: 'V6', status: 'Done', effort: 1, ord: 4),
  w('Battery', parent: 'V6', effort: 1, waits: ['Battery tray'], ord: 5),
  w('Final assembly', parent: 'Restoration', waits: ['V6'], ord: 6),
  w('Trim', parent: 'Final assembly', effort: 5, ord: 7),
  w('Polish', parent: 'Final assembly', effort: 2, waits: ['Trim'], ord: 8),
  w('V8 conversion', project: true, ord: 50),
  w('Install 302', parent: 'V8 conversion', ord: 9),
  w('Power steering', must: false, ord: 10),
];

void main() {
  test('several projects, open first; progress counts the bottom jobs', () {
    final all = mustang();
    expect(projectsOf(all).map((p) => p.id), ['Restoration', 'V8 conversion']);
    final r = all.first;
    expect(milestonesOf(r, all).map((m) => m.id), [
      'Ignition',
      'Cooling',
      'Battery tray',
      'Battery',
      'Trim',
      'Polish',
    ], reason: 'jobs with jobs inside count through them');
    final p = progressOf(r, all);
    expect((p.doneCount, p.count), (1, 6));
    expect((p.done, p.total), (1.0, 16.0));
    expect(carProject(all)!.project.id, 'Restoration');
    expect(pathOf(all[2], all), 'Restoration › V6 › Ignition');
  });

  test('timeline: waits and days place the bars; groups span their jobs', () {
    final all = mustang();
    final bars = {for (final b in timelineOf(all.first, all)) b.w.id: b};
    (double, double) at(String id) => (bars[id]!.start, bars[id]!.end);
    expect(at('Ignition'), (0.0, 3.0));
    expect(at('Cooling'), (3.0, 7.0), reason: 'waits for ignition');
    expect(at('Battery'), (1.0, 2.0), reason: 'waits for the tray');
    expect(at('V6'), (0.0, 7.0));
    expect(bars['V6']!.group, isTrue);
    expect(at('Final assembly'), (7.0, 14.0), reason: 'waits for the V6');
    expect(at('Trim'), (7.0, 12.0), reason: 'inside a job that waits');
    expect(at('Polish'), (12.0, 14.0));
    expect(bars['Trim']!.depth, 1);
  });

  test('timeline survives a loop in stored data', () {
    final all = [
      w('P', project: true),
      w('A', parent: 'P', waits: ['B']),
      w('B', parent: 'P', waits: ['A']),
    ];
    expect(timelineOf(all.first, all), hasLength(2));
  });

  test('an ordered project: each job waits for the one before', () {
    final all = [
      WishItem('P', {'title': 'P', 'project': true, 'sequential': true}),
      w('A', parent: 'P', effort: 2, ord: 1),
      w('B', parent: 'P', effort: 3, ord: 2),
    ];
    final bars = {for (final b in timelineOf(all.first, all)) b.w.id: b};
    expect((bars['B']!.start, bars['B']!.end), (2.0, 5.0));
  });

  testWidgets('tree, timeline and moving jobs in, in the basic view', (
    t,
  ) async {
    t.view.physicalSize = const Size(1236, 2700);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    if (shots) await t.runAsync(loadFonts);
    late Store st;
    await t.runAsync(() async {
      final (db, s) = await garage();
      st = s;
      final col = carDoc(db, 'm').collection('wish');
      for (final x in mustang()) {
        await col.doc(x.id).set(x.data);
      }
      // A job from the vehicle record, not yet in the project.
      await col.doc('Alignment').set({
        'title': 'Wheel alignment',
        'need': 'must',
        'must': true,
        'status': 'Open',
        'ord': 11,
      });
      await st.setShowAll(false);
      await settleDown();
    });
    await t.pumpWidget(
      StoreScope(
        store: st,
        child: MaterialApp(
          theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
          debugShowCheckedModeBanner: false,
          builder: (c, child) => StoreScope(store: st, child: child!),
          home: Scaffold(body: WishViews(car: st.car('m')!)),
        ),
      ),
    );
    await t.pumpAndSettle();
    // Projects open, first level shown; jobs inside V6 closed.
    expect(find.text('Restoration'), findsOneWidget);
    expect(find.text('V8 conversion'), findsOneWidget);
    expect(find.text('V6'), findsOneWidget);
    expect(find.text('Ignition'), findsNothing);
    expect(
      find.text('1 of 6 jobs done · 1 of 16 days done — 6%'),
      findsOneWidget,
    );
    expect(
      find.text('Wishlist (not in a project)'.toUpperCase()),
      findsOneWidget,
    );
    expect(find.text('Power steering'), findsOneWidget);
    await t.tap(find.text('V6'));
    await t.pumpAndSettle();
    // Tapping the title opens the editor; the chevron opens the job.
    expect(find.text('Wishlist'), findsWidgets);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(
        of: find.ancestor(of: find.text('V6'), matching: find.byType(JobRow)),
        matching: find.byIcon(Icons.chevron_right),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Ignition'), findsOneWidget);
    expect(find.text('Waits for Ignition'), findsOneWidget);
    expect(
      find.text('Waits for Battery tray'),
      findsNothing,
      reason: 'the tray is done',
    );
    await shot(t, '1-projects');

    // Move the alignment into Restoration from the project menu.
    await t.tap(find.byTooltip('Project menu').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Move jobs in here…'));
    await t.pumpAndSettle();
    await t.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'align',
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Wheel alignment').last);
    await t.pumpAndSettle();
    await shot(t, '3-move-in');
    await t.tap(find.text('Move 1'));
    await t.pumpAndSettle();
    await t.runAsync(settleDown);
    await t.pumpAndSettle();
    expect(
      st.wishOf('m').singleWhere((x) => x.id == 'Alignment').parent,
      'Restoration',
    );
    expect(find.text('MUST DO (NOT IN A PROJECT)'), findsNothing);

    await t.tap(find.text('Timeline'));
    await t.pumpAndSettle();
    expect(find.text('RESTORATION'), findsOneWidget);
    expect(find.text('Polish'), findsOneWidget);
    expect(find.textContaining('about 14 days'), findsOneWidget);
    await shot(t, '2-timeline');
  });
}
