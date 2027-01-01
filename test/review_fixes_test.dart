// Fixes after the outside review of v0.61.0 (owner 2027-01-01, "Yes do
// all"): search shows everything, no km due date from an older service, a
// total says what it misses, and photo links to physical parts are checked.
import 'package:carprojects/calc.dart';
import 'package:carprojects/integrity.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/plan.dart';
import 'package:carprojects/screens/build_sheet.dart' show PhotoPage;
import 'package:carprojects/screens/cost_editor.dart';
import 'package:carprojects/screens/jobs.dart' show JobEditor;
import 'package:carprojects/screens/maint.dart' show dueText;
import 'package:carprojects/screens/search.dart';
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_money/garage_money.dart';
import 'package:material_ui/material_ui.dart';

import 'stage3_test.dart' show carDoc, garage, settleDown;

Future<void> _open(
  WidgetTester t,
  Store st,
  Widget page, {
  double width = 1236,
}) async {
  t.view.physicalSize = Size(width, 4200);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    StoreScope(
      store: st,
      child: MaterialApp(
        theme: ThemeData(brightness: Brightness.dark),
        home: page,
      ),
    ),
  );
  await t.pumpAndSettle();
}

Job _service(String id, String date, {int? km}) => Job(id, {
  'tarih': date,
  'maint': ['m'],
  'km': ?km,
});

void main() {
  group('km due', () {
    MaintItem oil({int? years}) =>
        MaintItem('m', {'item': 'Oil', 'km': 10000, 'years': ?years});
    Due due(List<Job> jobs, {int? years}) =>
        dueOf(oil(years: years), '2026-12-07', carKm: 91000, jobs: jobs);

    test('a later service without km gives no km due date', () {
      final d = due([
        _service('a', '2025-05-01', km: 80000),
        _service('b', '2026-05-01'),
      ], years: 1);
      expect(d.km, isNull);
      expect(d.kmUnsure, isTrue);
      expect(d.state, DueState.soon, reason: 'by the calendar: 2027');
      expect(dueText(d), contains('km of the last service not recorded'));
    });

    test('with no yearly interval it says when it was done', () {
      final d = due([
        _service('a', '2025-05-01', km: 80000),
        _service('b', '2026'),
      ]);
      expect(d.state, DueState.none);
      expect(dueText(d), startsWith('Done 2026'));
    });

    test('a year that may be the same service does not hide the km', () {
      final d = due([
        _service('a', '2026-05-01', km: 80000),
        _service('b', '2026'),
      ]);
      expect(d.kmUnsure, isFalse);
      expect(d.km, 90000);
      expect(d.state, DueState.overdue);
    });
  });

  test('a job total counts the amounts it misses', () {
    final m = Money([const Rate('2025-01-02', 40, 42)], today: '2025-12-31');
    final car = Car('p', {'currency': 'USD'});
    final costs = [
      Cost('c', {'tutar': 500, 'pb': 'USD', 'tarih': '2025-01-02'}),
    ];
    Job j(String date) => Job('j', {
      'tarih': date,
      'lines': [
        {
          'item': 'Parts',
          'costIds': ['c', 'deleted'],
        },
        {'item': 'Labour', 'tutar': 200, 'pb': 'USD'},
        {'item': 'No amount yet'},
      ],
    });
    expect(jobSum(j('2025-02-01'), car, costs, m), (700.0, 1));
    expect(jobSum(j(''), car, costs, m), (500.0, 2));
    expect(notCounted(0), '');
    expect(notCounted(2), '2 amounts not counted');
  });

  Future<Store> withRecords(WidgetTester t) async {
    late Store st;
    await t.runAsync(() async {
      final (db, s) = await garage();
      st = s;
      final p = carDoc(db, 'p');
      for (var i = 0; i < 45; i++) {
        await p.collection('photos').doc('ph$i').set({
          'url': '',
          'caption': 'Picture $i',
          'tarih': '2026-12-07',
        });
      }
      await p.collection('photos').doc('old').set({
        'url': '',
        'caption': 'Battery (old)',
        'tarih': '2026-12-07',
        'parts': ['gone-item', 'fog1'],
      });
      await p.collection('jobs').doc('j').set({
        'title': 'Fog lights fitted',
        'tarih': '2026-06-01',
        'photos': ['ph1', 'no-photo'],
        'lines': [
          {
            'item': 'Fog lights',
            'costIds': ['fogs', 'no-cost'],
          },
        ],
      });
      await settleDown();
    });
    return st;
  }

  testWidgets('search: Show all opens the rest of a group', (t) async {
    final st = await withRecords(t);
    await _open(t, st, const SearchPage(car: 'p', kind: 'Photos'));
    final list = find.byType(ListTile, skipOffstage: false);
    Future<void> to(Finder f) => t.scrollUntilVisible(
      f,
      600,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(list, findsWidgets);
    await to(find.text('Show all 46'));
    await t.tap(find.text('Show all 46'));
    await t.pumpAndSettle();
    expect(find.text('Show all 46'), findsNothing);
    await to(find.text('Battery (old)'));
    expect(find.text('Battery (old)'), findsOneWidget);
  });

  testWidgets('a broken photo link is listed and can be cleared', (t) async {
    final st = await withRecords(t);
    final links = brokenLinks(st).map((b) => b.link);
    expect(links, contains('physical part gone-item'));
    expect(links, isNot(contains('physical part fog1')));
    expect(links, contains('photo no-photo'));
    final old = st.photosOf('p').firstWhere((p) => p.id == 'old');
    await _open(t, st, PhotoPage(car: st.car('p')!, photo: old), width: 2400);
    final gone = find.byKey(const ValueKey('photo-gone-gone-item'));
    await t.scrollUntilVisible(
      gone,
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(gone);
    await t.pumpAndSettle();
    expect(gone, findsNothing);
    await t.tap(find.text('Save'));
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    final d = await t.runAsync(() => st.photosRef('p').doc('old').get());
    expect(d!.data()!['parts'], ['fog1']);
  });

  testWidgets('a cost in use is not deleted; an unused one is', (t) async {
    final st = await withRecords(t);
    final c = st.costsOf('p').single;
    expect(costUsers(st, 'p', c), [
      'Work done: Fog lights fitted',
      'Part: LED fog light',
      'Part: LED fog light',
    ]);
    expect(costUsers(st, 'p', Cost('other', {})), isEmpty);
    await _open(t, st, CostEditor(car: st.car('p')!, cost: c));
    await t.tap(find.byTooltip('Delete'));
    await t.pumpAndSettle();
    expect(find.text('This cost is in use'), findsOneWidget);
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(st.costsOf('p'), hasLength(1));
  });

  testWidgets('Work done says when its total is not complete', (t) async {
    final st = await withRecords(t);
    final j = st.jobsOf('p').single;
    await _open(t, st, JobEditor(car: st.car('p')!, job: j));
    final note = find.byKey(const ValueKey('uses-left-out'));
    await t.scrollUntilVisible(
      note,
      400,
      scrollable: find.byType(Scrollable).first,
    );
    expect(note, findsOneWidget);
    expect(find.text('Known total'), findsOneWidget);
  });
}
