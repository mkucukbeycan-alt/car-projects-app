// Photo page (owner 2026-12-15): the search box also filters the
// physical parts list, and identical pieces (14" Rim #1..#4) show as one
// line whose box tags them all. With SHOTS=1 it writes screenshots.
import 'dart:io';

import 'package:carprojects/net_photo.dart';
import 'package:carprojects/screens/build_sheet.dart' show PhotoPage;
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'parts_first_test.dart' show loadFonts;
import 'stage3_test.dart' show carDoc, col, garage, settleDown;

final shots = Platform.environment['SHOTS'] == '1';

Future<void> shot(WidgetTester t, String name) async {
  if (!shots) return;
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('shots/photo_parts/$name.png'),
  );
}

void main() {
  testWidgets('search filters physical parts; rims tag as a group', (t) async {
    t.view.physicalSize = const Size(2400, 6000);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    NetPhoto.debugBuilder = (url, fit) => const ColoredBox(
      color: Color(0xFF555555),
      child: SizedBox(height: 300),
    );
    addTearDown(() => NetPhoto.debugBuilder = null);
    if (shots) await t.runAsync(loadFonts);
    late Store st;
    await t.runAsync(() async {
      final (db, s) = await garage();
      st = s;
      for (var k = 1; k <= 4; k++) {
        await col(db, 'inventory').doc('rim$k').set({
          'name': '14" Rim #$k',
          'state': 'In stock',
          'carId': 'm',
          'createdAt': '2026-11-01',
        });
      }
      await col(db, 'inventory').doc('knob').set({
        'name': '4 SPEED 1965-66 Mustang COBRA 2 PC 1/2-20 CLEAR SHIFTER KNOBS',
        'state': 'In stock',
        'carId': 'm',
        'createdAt': '2026-11-01',
      });
      await col(db, 'inventory').doc('sbf').set({
        'name': 'SBF timing cover',
        'partNo': 'C5OE-6059',
        'state': 'In stock',
        'carId': 'm',
        'createdAt': '2026-11-01',
      });
      await carDoc(db, 'm').collection('photos').doc('ph1').set({
        'url': 'https://x/ph1.jpg',
        'role': 'Condition',
        'tarih': '2026-12-15',
      });
      await settleDown();
    });
    await t.pumpWidget(
      StoreScope(
        store: st,
        child: MaterialApp(
          home: PhotoPage(car: st.car('m')!, photo: st.photosOf('m').single),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.textContaining('PHYSICAL PARTS IN THIS PHOTO'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    // Rims show as one line, not four.
    expect(find.text('14" Rim × 4'), findsOneWidget);
    expect(find.text('14" Rim #1'), findsNothing);

    // The search filters the physical parts too.
    await t.enterText(find.byKey(const ValueKey('photo-part-search')), 'sbf');
    await t.pumpAndSettle();
    expect(find.text('SBF timing cover'), findsOneWidget);
    expect(find.text('14" Rim × 4'), findsNothing);
    expect(find.textContaining('SHIFTER KNOBS'), findsNothing);
    await t.ensureVisible(find.text('SBF timing cover'));
    await t.pumpAndSettle();
    await shot(t, '1-search-sbf');
    await t.tap(find.text('SBF timing cover'));
    await t.pumpAndSettle();

    // Tagged parts stay listed when the search changes.
    await t.enterText(find.byKey(const ValueKey('photo-part-search')), 'rim');
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('14" Rim × 4'));
    await t.pumpAndSettle();
    expect(find.text('SBF timing cover'), findsOneWidget);
    // The group's box tags all four rims.
    final group = find.ancestor(
      of: find.text('14" Rim × 4'),
      matching: find.byType(ListTile),
    );
    await t.tap(find.descendant(of: group, matching: find.byType(Checkbox)));
    await t.pumpAndSettle();
    expect(find.textContaining('4 in this photo'), findsOneWidget);
    // Open the group and take one rim out.
    await t.tap(find.text('14" Rim × 4'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('14" Rim #4'));
    await t.pumpAndSettle();
    await t.tap(find.text('14" Rim #4'));
    await t.pumpAndSettle();
    expect(find.textContaining('3 in this photo'), findsOneWidget);
    await t.ensureVisible(find.text('14" Rim × 4'));
    await t.pumpAndSettle();
    await shot(t, '2-rims-group');

    await t.tap(find.byKey(const ValueKey('photo-page-save')));
    await t.runAsync(settleDown);
    expect(st.photosOf('m').single.parts.toSet(), {
      'sbf',
      'rim1',
      'rim2',
      'rim3',
    });
  });
}
