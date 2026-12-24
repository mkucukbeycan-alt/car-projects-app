// Parts first (owner 2026-12-08 13:41Z): Work done fits and takes off
// PARTS; a location is an optional pick from the fixed list. This test
// drives the real Work done editor through the strut job the owner tried
// (UAT V-29) and checks what is stored. With SHOTS=1 it also writes
// screenshots of each step (flutter test --update-goldens).
import 'dart:io';

import 'package:carprojects/screens/inventory.dart' show InventoryTab;
import 'package:carprojects/screens/jobs.dart' show JobEditor;
import 'package:carprojects/store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'stage3_test.dart' show col, garage, settleDown;

final shots = Platform.environment['SHOTS'] == '1';

Future<void> loadFonts() async {
  const dir = '/opt/flutter/bin/cache/artifacts/material_fonts';
  final roboto = FontLoader('Roboto');
  for (final f in [
    'Roboto-Regular.ttf',
    'Roboto-Medium.ttf',
    'Roboto-Bold.ttf',
  ]) {
    roboto.addFont(
      Future.value(ByteData.sublistView(File('$dir/$f').readAsBytesSync())),
    );
  }
  await roboto.load();
  final icons = FontLoader('MaterialIcons')
    ..addFont(
      Future.value(
        ByteData.sublistView(
          File('$dir/MaterialIcons-Regular.otf').readAsBytesSync(),
        ),
      ),
    );
  await icons.load();
  // The app's heading font (Google Fonts, fetched at run time in the app),
  // when a copy is at hand: /tmp/fonts/BarlowCondensed-*.ttf.
  for (final (w, f) in const [
    ('600', 'SemiBold'),
    ('600italic', 'SemiBoldItalic'),
    ('700', 'Bold'),
    ('700italic', 'BoldItalic'),
    ('800', 'ExtraBold'),
    ('800italic', 'ExtraBoldItalic'),
  ]) {
    final file = File('/tmp/fonts/BarlowCondensed-$f.ttf');
    if (!file.existsSync()) continue;
    await (FontLoader('BarlowCondensed_$w')
          ..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync()))))
        .load();
  }
}

Future<void> shot(WidgetTester t, String name) async {
  if (!shots) return;
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('shots/parts_first/$name.png'),
  );
}

/// Scrolls [f] into view first (sheets and lists scroll), then taps it.
Future<void> tapIn(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
}

void main() {
  testWidgets('strut job: fit a kit, take off an old mount by name', (t) async {
    if (shots) await t.runAsync(loadFonts);
    // The test font is wider than Roboto: a taller screen keeps the
    // buttons on it when no screenshots are taken.
    t.view.physicalSize = Size(1236, shots ? 2700 : 3600);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    late Store st;
    await t.runAsync(() async {
      final (db, s) = await garage();
      st = s;
      for (final k in [1, 2]) {
        await col(db, 'inventory').doc('kit$k').set({
          'name': 'Porsche Strut Mount Kit #$k',
          'state': 'In stock',
          'carId': 'p',
          'costCar': 'p',
          'cost': 'fogs',
          'unitCost': 50.0,
          'pb': 'EUR',
          'createdAt': '2026-05-02',
        });
      }
      await settleDown();
    });
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(
      StoreScope(
        store: st,
        child: MaterialApp(
          navigatorKey: nav,
          theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Roboto'),
          home: const Scaffold(body: SizedBox()),
        ),
      ),
    );
    nav.currentState!.push(
      MaterialPageRoute(
        builder: (_) => StoreScope(
          store: st,
          child: JobEditor(car: st.car('p')!),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'Front struts');
    // Add: search, tick the part. No build position is asked.
    await tapIn(t, find.byKey(const ValueKey('uses-add')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'strut');
    await t.pumpAndSettle();
    await shot(t, '1-fitted-search');
    // The two kits of one purchase are one line (v0.31.1); #1 is taken.
    await t.tap(find.text('Porsche Strut Mount Kit × 2'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('uses-done')));
    await t.pumpAndSettle();
    // Both pieces are in; its row's sheet lowers it to one.
    await tapIn(t, find.text('Porsche Strut Mount Kit'));
    await t.pumpAndSettle();
    expect(find.text('2 of 2'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('use-less')));
    await t.pumpAndSettle();
    expect(find.text('1 of 2'), findsOneWidget);
    // Optional location, guessed from the name.
    await t.tap(find.byKey(const ValueKey('use-where')));
    await t.pumpAndSettle();
    await tapIn(t, find.text('Front left'));
    await t.pumpAndSettle();
    await shot(t, '2-location');
    await tapIn(t, find.text('Use this'));
    await t.pumpAndSettle();

    await t.tap(find.byKey(const ValueKey('use-ok')));
    await t.pumpAndSettle();

    // Taken off: parts on the car by name; the old mount has no record.
    await tapIn(t, find.byKey(const ValueKey('uses-taken-off')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'Old strut mount');
    await t.pumpAndSettle();
    await shot(t, '3-taken-off-search');
    await t.tap(
      find.text('Add “Old strut mount” (an old part with no record)'),
    );
    await t.pumpAndSettle();
    await tapIn(t, find.text('Front left'));
    await t.pumpAndSettle();
    await tapIn(t, find.text('Use this'));
    await t.pumpAndSettle();
    await t.tap(find.text('Keep as spare'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.textContaining('Taken off: Old strut mount'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Porsche Strut Mount Kit #1'), findsOneWidget);
    expect(
      find.textContaining('Fitted · Chassis › Suspension · Front left'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Taken off: Old strut mount · Chassis › Suspension · Front left',
      ),
      findsOneWidget,
    );
    await shot(t, '4-work-done');

    // Save: the kit is fitted, the old mount is a spare, both located.
    await t.tap(find.text('Save'));
    await t.runAsync(() async {
      for (var k = 0; k < 20 && st.jobsOf('p').isEmpty; k++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await settleDown();
    });
    await t.pumpAndSettle();
    final kit = st.item('kit1')!;
    expect(kit.state, 'Fitted');
    expect(kit.carId, 'p');
    expect(kit.loc, {
      'sys': 'Chassis',
      'sub': 'Suspension',
      'side': 'Front left',
    });
    final old = st.items.singleWhere((i) => i.name == 'Old strut mount');
    expect(old.state, isNot('Fitted'));
    expect(old.loc['side'], 'Front left');

    // The Parts list shows the location and finds it by location words.
    nav.currentState!.push(
      MaterialPageRoute(
        builder: (_) => StoreScope(
          store: st,
          child: const Scaffold(body: InventoryTab()),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'suspension');
    await t.pumpAndSettle();
    expect(find.text('Porsche Strut Mount Kit #1'), findsOneWidget);
    expect(find.text('Old strut mount'), findsOneWidget);
    await shot(t, '5-parts-list');
  });
}
