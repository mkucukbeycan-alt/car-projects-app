// Redesign stage 1 (board and owner, 2026-12-08): navigation shell and the
// memoized vehicle dashboard. Presentation only, no schema change. These
// tests cover the block rules, the memo, the time to build a dashboard,
// and end-to-end workflows through the real widgets. Every widget test runs
// on a Store whose database throws on any use (_NoDb), so a page that read
// or listened to Firestore while being built or navigated would fail.
import 'package:cloud_firestore/cloud_firestore.dart' hide Sum;
import 'package:carprojects/dashboard.dart';
import 'package:carprojects/logos.dart' show LogoBadge;
import 'package:carprojects/models.dart';
import 'package:carprojects/silhouettes.dart' show namedPaint;
import 'package:carprojects/screens/cars.dart';
import 'package:carprojects/screens/cost_editor.dart';
import 'package:carprojects/screens/global_nav.dart';
import 'package:carprojects/screens/notebook.dart' show WishEditor;
import 'package:carprojects/screens/search.dart';
import 'package:carprojects/screens/vehicle.dart';
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A database that fails on any use: a screen that reads or listens to
/// Firestore while it is built throws.
class _NoDb implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw StateError('Firestore used: ${i.memberName}');
}

final today = DateTime(2026, 12, 8);

Car porsche() => Car('p', {
  'name': 'Porsche 997.1 C4S Cabriolet',
  'make': 'Porsche',
  'currency': 'EUR',
});
Car mercedes() => Car('e', {
  'name': 'Mercedes E 200 d',
  'make': 'Mercedes-Benz',
  'currency': 'EUR',
});
Car mustang() => Car('m', {'name': "74' Mustang II", 'make': 'Ford'});

CarDashboard dash(
  Car car, {
  List<WishItem> wishes = const [],
  List<NoteEntry> notes = const [],
  List<MaintItem> maint = const [],
  List<Job> jobs = const [],
  List<CarDoc> docs = const [],
  List<CarPhoto> photos = const [],
  List<Cost> costs = const [],
  List<Budget> budgets = const [],
}) => dashboardFor(
  car: car,
  wishes: wishes,
  notes: notes,
  maint: maint,
  jobs: jobs,
  docs: docs,
  photos: photos,
  costs: costs,
  budgets: budgets,
  items: const [],
  today: today,
);

List<BlockKind> kinds(CarDashboard d) => [for (final b in d.blocks) b.kind];

Store demoStore() {
  final st = Store('u', db: _NoDb());
  st.carsLoaded = true;
  // Written for the full app (Settings > Show everything on).
  st.garageSettings = const {'showAll': true};
  st.cars = [porsche(), mercedes(), mustang()];
  st.wish['p'] = [
    WishItem('w1', {'title': 'Replace AOS', 'must': true, 'status': 'Open'}),
    WishItem('w2', {'title': 'Front lip', 'status': 'Open'}),
  ];
  st.notes['p'] = [
    NoteEntry('n1', {
      'kind': 'Question',
      'title': 'Coolant smell after a long drive',
      'status': 'Open',
      'tarih': '2026-11-20',
    }),
  ];
  st.costs['p'] = [
    Cost('c1', {
      'item': 'Kayser AOS',
      'tutar': 412.5,
      'pb': 'EUR',
      'tarih': '2026-10-01',
      'inv': 'none',
    }),
  ];
  st.docs['e'] = [
    CarDoc('d1', {'kind': 'Insurance', 'title': 'Kasko', 'due': '2026-12-30'}),
  ];
  return st;
}

Future<void> show(WidgetTester t, Store st, Widget home) async {
  t.view.physicalSize = const Size(1236, 2700); // 412 × 900 phone
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    StoreScope(
      store: st,
      child: MaterialApp(home: home),
    ),
  );
  await t.pump();
}

void main() {
  group('dashboard rules (relevance, no empty blocks)', () {
    test('a daily driver with only papers stays calm', () {
      final d = dash(
        mercedes(),
        docs: [
          CarDoc('d1', {
            'kind': 'Insurance',
            'title': 'Kasko',
            'due': '2026-12-30',
          }),
          CarDoc('d2', {
            'kind': 'Inspection',
            'title': 'Muayene',
            'due': '2027-09-01',
          }),
        ],
      );
      expect(kinds(d), [BlockKind.attention, BlockKind.papers]);
      expect(d.blocks.first.lines.single.title, 'Kasko');
      expect(d.blocks.first.lines.single.sub, contains('in 22 days'));
      expect(d.blocks[1].summary, contains('Muayene'));
      expect(d.actions, contains(QuickAction.document));
    });

    test('nothing recorded: no blocks at all', () {
      expect(dash(mercedes()).blocks, isEmpty);
    });

    test('enthusiast car: must do, investigations, wishlist, recent', () {
      final st = demoStore();
      final d = dash(porsche(), wishes: st.wishOf('p'), notes: st.notesOf('p'));
      expect(kinds(d), [
        BlockKind.mustDo,
        BlockKind.investigations,
        BlockKind.wishlist,
        BlockKind.recent,
      ]);
      expect(d.left.map((b) => b.kind), [BlockKind.mustDo]);
      expect(d.right.first.kind, BlockKind.investigations);
      expect(d.actions, contains(QuickAction.question));
    });

    test('restoration project leads; its milestones are not repeated', () {
      final d = dash(
        mustang(),
        wishes: [
          WishItem('pr', {'title': 'Restoration', 'project': true}),
          WishItem('a', {
            'title': 'Complete current V6',
            'parent': 'pr',
            'must': true,
            'effort': 30,
            'status': 'Done',
          }),
          WishItem('b', {
            'title': 'Ignition system',
            'parent': 'pr',
            'must': true,
            'effort': 5,
            'ord': 2,
          }),
          WishItem('c', {'title': 'Battery tray', 'must': true}),
        ],
      );
      expect(kinds(d).first, BlockKind.project);
      final p = d.blocks.first;
      expect(p.project, isNotNull);
      expect(p.lines.map((l) => l.title), ['Ignition system']);
      final must = d.blocks.firstWhere((b) => b.kind == BlockKind.mustDo);
      expect(must.lines.map((l) => l.title), ['Battery tray']);
    });

    test('overdue maintenance needs attention; a plan with nothing due', () {
      final over = dash(
        porsche(),
        maint: [
          MaintItem('m1', {
            'item': 'Brake fluid',
            'years': 2,
            'done': ['2020'],
          }),
        ],
      );
      expect(kinds(over).first, BlockKind.attention);
      expect(over.blocks.first.lines.single.urgent, isTrue);
      final calm = dash(
        porsche(),
        maint: [
          MaintItem('m2', {'item': 'Wipers'}),
        ],
      );
      final m = calm.blocks.single;
      expect(m.kind, BlockKind.maintenance);
      expect(m.summary, 'Nothing due this year');
    });

    test('no amounts anywhere on the dashboard', () {
      final st = demoStore();
      final d = dash(
        porsche(),
        wishes: st.wishOf('p'),
        notes: st.notesOf('p'),
        costs: st.costsOf('p'),
      );
      final text = [
        for (final b in d.blocks) ...[
          b.summary,
          for (final l in b.lines) '${l.title} ${l.sub}',
        ],
      ].join('\n');
      expect(text, isNot(contains('412')));
      expect(text, isNot(contains('€')));
      expect(text, isNot(contains('Kayser')));
    });
  });

  group('stage 1 polish (board feedback, 2026-12-08)', () {
    test('status in words: condition and what is next, no counts', () {
      final r = dash(
        Car('m', {'name': 'Mustang', 'condition': 'Under restoration'}),
        wishes: [
          WishItem('pr', {'title': 'Restoration', 'project': true}),
          WishItem('b', {
            'title': 'Ignition system',
            'parent': 'pr',
            'must': true,
          }),
        ],
      );
      expect(r.status, 'Under restoration · next: Ignition system');
      final e = dash(
        Car('e', {'name': 'E 200 d', 'condition': 'Running'}),
        docs: [
          CarDoc('d1', {
            'kind': 'Insurance',
            'title': 'Kasko',
            'due': '2026-12-30',
          }),
        ],
      );
      expect(e.status, 'Running · Kasko renews in 22 days');
      expect(dash(Car('x', {'condition': 'Running'})).status, 'Running');
    });

    test('a drawn body style takes the recorded colour', () {
      expect(namedPaint('Grey'), isNotNull);
      expect(namedPaint('BRC metallic red'), namedPaint('Red'));
      expect(namedPaint('Bahama'), isNull);
    });

    testWidgets('Home: no photo button over the blocks, no repeated logo', (
      t,
    ) async {
      final st = demoStore();
      await show(t, st, const VehiclePage(carId: 'p'));
      expect(find.text('Take photo'), findsNothing);
      expect(find.text('Photo'), findsOneWidget); // the quick action
      expect(
        find.byType(LogoBadge).evaluate().length,
        lessThanOrEqualTo(1),
      ); // app bar only
      await t.tap(find.text('All sections'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('section-photos')));
      await t.pumpAndSettle();
      expect(find.text('Take photo'), findsOneWidget);
    });
  });

  group('memo: rebuild only what changed', () {
    test('same lists: no rebuild; one car changes: only that car', () {
      final st = demoStore();
      final memo = DashboardMemo();
      CarDashboard of(Car c) => memo.of(
        car: c,
        wishes: st.wishOf(c.id),
        notes: st.notesOf(c.id),
        maint: st.maintOf(c.id),
        jobs: st.jobsOf(c.id),
        docs: st.docsOf(c.id),
        docsKeys: [st.library, st.docs[c.id]],
        photos: st.photosOf(c.id),
        costs: st.costsOf(c.id),
        budgets: st.budgetOf(c.id),
        items: st.items,
        today: today,
      );
      final p = st.cars[0], e = st.cars[1];
      final a = of(p);
      of(e);
      expect(memo.builds, 2);
      expect(identical(of(p), a), isTrue);
      of(e);
      expect(memo.builds, 2);
      // A snapshot of the Porsche's wishlist replaces its list.
      st.wish['p'] = [...st.wishOf('p')];
      of(p);
      of(e);
      expect(memo.builds, 3);
    });

    test('a new day rebuilds', () {
      final memo = DashboardMemo();
      final c = mercedes();
      CarDashboard of(DateTime d) => memo.of(
        car: c,
        wishes: const [],
        notes: const [],
        maint: const [],
        jobs: const [],
        docs: const [],
        docsKeys: const [],
        photos: const [],
        costs: const [],
        budgets: const [],
        items: const [],
        today: d,
      );
      of(DateTime(2026, 12, 8, 9));
      of(DateTime(2026, 12, 8, 18));
      expect(memo.builds, 1);
      of(DateTime(2026, 12, 9));
      expect(memo.builds, 2);
    });
  });

  test('performance: 500 records of each kind', () {
    final wishes = [
      for (var i = 0; i < 500; i++)
        WishItem('w$i', {'title': 'Work $i', 'must': i.isEven, 'ord': i}),
    ];
    final notes = [
      for (var i = 0; i < 500; i++)
        NoteEntry('n$i', {
          'kind': i % 3 == 0 ? 'Question' : 'Note',
          'title': 'Note $i',
          'status': 'Open',
          'tarih': '2026-${(i % 12 + 1).toString().padLeft(2, '0')}-01',
        }),
    ];
    final maint = [
      for (var i = 0; i < 100; i++)
        MaintItem('m$i', {
          'item': 'Item $i',
          'years': 1 + i % 4,
          'done': ['${2020 + i % 6}'],
        }),
    ];
    final photos = [
      for (var i = 0; i < 500; i++)
        CarPhoto('p$i', {'url': '', 'tarih': '2026-01-${i % 28 + 1}'}),
    ];
    final sw = Stopwatch()..start();
    const runs = 50;
    for (var i = 0; i < runs; i++) {
      dash(
        porsche(),
        wishes: wishes,
        notes: notes,
        maint: maint,
        photos: photos,
      );
    }
    sw.stop();
    final ms = sw.elapsedMicroseconds / runs / 1000;
    // ignore: avoid_print
    print(
      'dashboard build, 500 wishes/notes/photos + 100 maint: '
      '${ms.toStringAsFixed(2)} ms',
    );
    expect(ms, lessThan(20)); // debug-mode test VM; release is faster
  });

  group('workflows (end to end through the real widgets)', () {
    setUp(() => homeTab.value = 0);

    testWidgets('garage → car → All sections → Parts → back to garage', (
      t,
    ) async {
      final st = demoStore();
      await show(t, st, const CarsPage());
      expect(find.text('Job board'), findsNothing);
      await t.tap(find.text('Porsche 997.1 C4S Cabriolet').first);
      await t.pumpAndSettle();
      expect(find.byType(VehiclePage), findsOneWidget);
      expect(find.byKey(const ValueKey('block-mustDo')), findsOneWidget);
      expect(find.text('Replace AOS'), findsOneWidget);
      await t.tap(find.text('All sections'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('section-parts')));
      await t.pumpAndSettle();
      expect(find.text('Build sheet'), findsOneWidget);
      expect(find.text('Add part'), findsOneWidget);
      await t.tap(find.text('Home'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('block-mustDo')), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.byType(VehiclePage), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('Add inside a car: that car, no car picker', (t) async {
      final st = demoStore();
      await show(t, st, const VehiclePage(carId: 'p'));
      await t.tap(find.text('Add'));
      await t.pumpAndSettle();
      expect(
        find.text('Adding to Porsche 997.1 C4S Cabriolet'),
        findsOneWidget,
      );
      await t.tap(find.text('Cost or purchase'));
      await t.pumpAndSettle();
      // One cost entry: where it belongs comes next, this car first.
      expect(find.text('Where does it belong?'), findsOneWidget);
      expect(find.text('The garage (no car)'), findsOneWidget);
      await t.tap(find.text('Bought for this car').first);
      await t.pumpAndSettle();
      expect(find.text('Which car?'), findsNothing);
      final e = t.widget<CostEditor>(find.byType(CostEditor));
      expect(e.car.id, 'p');
      expect(t.takeException(), isNull);
    });

    testWidgets('Search from a car opens on top; Back returns to the car', (
      t,
    ) async {
      final st = demoStore();
      await show(t, st, const VehiclePage(carId: 'p'));
      await t.tap(find.text('Search').last);
      await t.pumpAndSettle();
      expect(find.byType(SearchPage), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.byType(VehiclePage), findsOneWidget);
    });

    testWidgets('Settings and Garage from a car return to the home', (t) async {
      final st = demoStore();
      await show(t, st, const CarsPage());
      await t.tap(find.text('Porsche 997.1 C4S Cabriolet').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Settings'));
      await t.pumpAndSettle();
      expect(find.byType(VehiclePage), findsNothing);
      expect(homeTab.value, 2);
      await t.tap(find.text('Porsche 997.1 C4S Cabriolet').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Garage'));
      await t.pumpAndSettle();
      expect(find.byType(VehiclePage), findsNothing);
      expect(homeTab.value, 0);
    });

    testWidgets('a dashboard line opens its record', (t) async {
      final st = demoStore();
      await show(t, st, const VehiclePage(carId: 'p'));
      await t.tap(find.text('Replace AOS'));
      await t.pumpAndSettle();
      final e = t.widget<WishEditor>(find.byType(WishEditor));
      expect(e.item?.id, 'w1');
    });

    testWidgets('investigation question from the Investigations section', (
      t,
    ) async {
      final st = demoStore();
      await show(t, st, const VehiclePage(carId: 'p'));
      await t.tap(find.text('All sections'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('section-investigations')));
      await t.pumpAndSettle();
      expect(find.text('Coolant smell after a long drive'), findsOneWidget);
      expect(find.text('Add question'), findsOneWidget);
    });

    testWidgets('daily driver: one block, the insurance renewal', (t) async {
      final st = demoStore();
      await show(t, st, const VehiclePage(carId: 'e'));
      expect(find.byKey(const ValueKey('block-attention')), findsOneWidget);
      expect(find.text('Kasko'), findsOneWidget);
      for (final k in ['mustDo', 'maintenance', 'investigations', 'project']) {
        expect(find.byKey(ValueKey('block-$k')), findsNothing, reason: k);
      }
    });

    testWidgets('amounts only in Finances', (t) async {
      final st = demoStore();
      // Both modes: Show everything on, then the simple skeleton.
      for (final all in [true, false]) {
        st.garageSettings = {'showAll': all};
        await t.pumpWidget(const SizedBox());
        await show(t, st, const VehiclePage(carId: 'p'));
        for (final s in sectionsFor(all)) {
          if (s == VSection.finances) continue;
          await t.tap(find.text('All sections'));
          await t.pumpAndSettle();
          await t.tap(find.byKey(ValueKey('section-${s.name}')));
          await t.pumpAndSettle();
          expect(find.textContaining('412'), findsNothing, reason: s.label);
        }
      }
      await t.tap(find.text('All sections'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('section-finances')));
      await t.pumpAndSettle();
      expect(find.text('Summary'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  group('owner UAT V-27 (2026-12-08)', () {
    Future<void> openCar(WidgetTester t, Store st) async {
      t.view.physicalSize = const Size(1236, 2700);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        StoreScope(
          store: st,
          child: MaterialApp(
            home: Builder(
              builder: (c) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(c).push(
                    MaterialPageRoute(
                      builder: (_) => StoreScope(
                        store: st,
                        child: const VehiclePage(carId: 'p'),
                      ),
                    ),
                  ),
                  child: const Text('GARAGE'),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('GARAGE'));
      await t.pumpAndSettle();
    }

    Future<void> back(WidgetTester t) async {
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
    }

    testWidgets('Back closes the sections sheet, then a section returns '
        'to the car Home, then Home leaves the car', (t) async {
      await openCar(t, demoStore());
      await t.tap(find.text('All sections'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('section-photos')), findsOneWidget);
      await back(t);
      expect(find.byKey(const ValueKey('section-photos')), findsNothing);
      expect(find.byType(VehiclePage), findsOneWidget);

      await t.tap(find.text('All sections'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('section-maintenance')));
      await t.pumpAndSettle();
      expect(find.text('Maintenance'), findsWidgets);
      await back(t);
      expect(find.byType(VehiclePage), findsOneWidget);
      expect(find.byKey(const ValueKey('block-mustDo')), findsOneWidget);
      await back(t);
      expect(find.byType(VehiclePage), findsNothing);
      expect(find.text('GARAGE'), findsOneWidget);
    });

    testWidgets('search from a car starts on that car and section', (t) async {
      await openCar(t, demoStore());
      await t.tap(find.text('All sections'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('section-maintenance')));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Search'));
      await t.pumpAndSettle();
      final chips = t.widgetList<ChoiceChip>(find.byType(ChoiceChip));
      final on = [
        for (final c in chips)
          if (c.selected) ((c.label as Text).data ?? ''),
      ];
      expect(on, containsAll(['Porsche 997.1 C4S Cabriolet', 'Maintenance']));
    });

    testWidgets('a sideways swipe moves to the next car, same section', (
      t,
    ) async {
      await openCar(t, demoStore());
      expect(find.text('Porsche 997.1 C4S Cabriolet'), findsWidgets);
      await t.fling(
        find.byKey(const ValueKey('block-mustDo')),
        const Offset(-300, 0),
        1500,
      );
      await t.pumpAndSettle();
      expect(find.text('Mercedes E 200 d'), findsWidgets);
      await t.fling(find.text('Kasko').first, const Offset(300, 0), 1500);
      await t.pumpAndSettle();
      expect(find.text('Porsche 997.1 C4S Cabriolet'), findsWidgets);
    });
  });
}
