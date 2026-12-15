// Owner 2026-12-15: a tyre set to Fitted on the part page still offered
// "Fit to a car…" and its history had no fitting. A part fitted without a
// build sheet position (parts first) now shows where it is with Take off,
// and saving the Fitted state by hand records a fitting.
import 'package:carprojects/location.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/part_history.dart';
import 'package:carprojects/screens/inventory.dart' show ItemPage;
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'stage3_test.dart' show carDoc, col, garage, settleDown;

Future<Store> open(WidgetTester t, Map<String, dynamic> tyre) async {
  late Store st;
  await t.runAsync(() async {
    final (db, s) = await garage();
    st = s;
    await carDoc(db, 'm').collection('build').doc('ftyres').set({
      'unit': 'Wheels and tyres',
      'name': 'Front tyres',
      'place': 'Fitted',
      'fittedOn': '2025-05-10',
      'items': ['tyre'],
    });
    await col(db, 'inventory').doc('tyre').set(tyre);
    await settleDown();
  });
  final i = st.item('tyre')!;
  await t.pumpWidget(
    MaterialApp(
      builder: (c, child) => StoreScope(store: st, child: child!),
      home: Builder(
        builder: (c) => Scaffold(
          body: TextButton(
            onPressed: () =>
                Navigator.of(c)
                    .push(MaterialPageRoute(builder: (_) => ItemPage(item: i))),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
  return st;
}

void main() {
  final tyre = {
    'name': 'Tyres (Nankang 245/50 R14) #1',
    'brand': 'Nankang',
    'state': 'In stock',
    'carId': 'm',
    'loc': {'sys': 'chassis', 'sub': 'wheels', 'side': 'rear'},
    'createdAt': '2026-12-14',
  };

  testWidgets('fitted with no build position: where it is + Take off', (
    t,
  ) async {
    t.view.physicalSize = const Size(1236, 3600);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await open(t, {...tyre, 'state': 'Fitted'});
    expect(find.text('Fit to a car…'), findsNothing);
    expect(find.widgetWithText(ListTile, 'Mustang'), findsOneWidget);
    expect(find.text('Take off'), findsOneWidget);
  });

  testWidgets('choosing Fitted and saving records a fitting', (t) async {
    t.view.physicalSize = const Size(1236, 3600);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final st = await open(t, tyre);
    expect(find.text('Fit to a car…'), findsOneWidget);
    await t.tap(find.text('Fitted').first);
    await t.pumpAndSettle();
    expect(find.text('Fit to a car…'), findsNothing);
    expect(
      find.text('Save to record it as fitted; you will be asked when.'),
      findsOneWidget,
    );
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.text('When was it fitted?'), findsOneWidget);
    await t.tap(find.text('Year only…'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, '2025');
    await t.tap(find.text('OK').last);
    await t.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await settleDown();
    });
    await t.pumpAndSettle();
    final i = st.item('tyre')!;
    expect(i.state, 'Fitted');
    expect(effectiveEvents(i.history).map((e) => e.act), [
      'baseline',
      'fitted',
    ]);
    expect(fittedOn(i), '2025');
    // Fitted before the record was made: the baseline moves back with it,
    // so the part reads Fitted, not "Recorded as In stock" afterwards.
    expect(effectiveEvents(i.history).first.date, '2025');
    await t.pump(const Duration(seconds: 2)); // dialog fields disposed
    expect(currentState(i.history).state?.state, 'Fitted');
    expect(Item('x', i.toMap()).fitted, isTrue);
  });

  test('a build position gives a location', () {
    expect(sideOf('Front tyres'), 'Front');
    expect(sideOf('LH rear lamp'), 'Rear left');
    expect(sideOf('Door trim'), '');
    expect(
      locText(
        locOfPosition(
          system: '',
          unit: 'Wheels and tyres',
          name: 'Front tyres',
        ),
      ),
      'Chassis › Wheels & tyres · Front',
    );
  });

  testWidgets('front tyre fitted as "Front tyres", no location: shows one', (
    t,
  ) async {
    t.view.physicalSize = const Size(1236, 3600);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final st = await open(t, {
      ...tyre,
      'name': 'Tyres (Nankang 195/60/R14) #1',
      'state': 'Fitted',
      'slot': 'ftyres',
      'loc': null,
    });
    expect(
      locText(st.locOfItem(st.item('tyre')!)),
      'Chassis › Wheels & tyres · Front',
    );
    expect(find.text('Chassis › Wheels & tyres · Front'), findsWidgets);
    expect(find.text('Location on the car (optional)'), findsNothing);
    expect(find.text('Take off'), findsOneWidget);
  });

  test('redate a fitting: reversal + the event again, baseline moved', () {
    final i = Item('b', {
      'name': 'Battery',
      'state': 'Fitted',
      'carId': 'p',
      'createdAt': '2026-12-07',
      'history': [
        {
          'id': 'base',
          'act': 'baseline',
          'date': '2026-12-07',
          'state': 'In stock',
        },
        {'id': 'h1', 'act': 'fitted', 'date': '2026-12-15', 'car': 'p'},
      ],
    });
    final h = [...i.history, ...redateEvents(i, lastFitId(i), '2026-09-12')];
    final eff = effectiveEvents(h);
    expect(eff.map((e) => '${e.act} ${e.date}'), [
      'baseline 2026-09-12',
      'fitted 2026-09-12',
    ]);
    expect(currentState(h).state?.state, 'Fitted');
    expect(fittedOn(Item('b', {...i.toMap(), 'history': h})), '2026-09-12');
  });

  testWidgets('windshield fitted before history: date from its position, '
      'set it; no "Parts on it"', (t) async {
    t.view.physicalSize = const Size(1236, 3600);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final st = await open(t, {
      'name': 'Ön Cam -Sekurit OEM',
      'state': 'Fitted',
      'carId': 'm',
      'slot': 'ftyres',
    });
    expect(find.textContaining('fitted 10.05.2025'), findsOneWidget);
    expect(find.text('PARTS ON IT'), findsNothing);
    await t.scrollUntilVisible(
      find.textContaining('Change fitted date'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Change fitted date'));
    await t.pumpAndSettle();
    await t.tap(find.text('Year only…'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, '2024');
    await t.tap(find.text('OK').last);
    await t.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await settleDown();
    });
    await t.pumpAndSettle();
    expect(fittedOn(st.item('tyre')!), '2024');
    expect(currentState(st.item('tyre')!.history).state?.state, 'Fitted');
    await t.pump(const Duration(seconds: 2));
  });
}
