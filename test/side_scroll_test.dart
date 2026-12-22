// Sideways rows with a mouse (owner 2026-12-22): arrows, click and drag.
import 'package:carprojects/side_scroll.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _left = ValueKey('side-left'), _right = ValueKey('side-right');

void main() {
  late ScrollController row;
  late List<int> tapped;

  Future<void> pump(WidgetTester t, {int chips = 30}) async {
    row = ScrollController();
    tapped = [];
    addTearDown(row.dispose);
    await t.pumpWidget(
      MaterialApp(
        scrollBehavior: const AppScrollBehavior(),
        home: Scaffold(
          body: ListView(
            children: [
              SingleChildScrollView(
                controller: row,
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (var i = 0; i < chips; i++)
                      ChoiceChip(
                        label: Text('Chip $i'),
                        selected: false,
                        onSelected: (_) => tapped.add(i),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 2000),
            ],
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<TestGesture> mouse(WidgetTester t) async {
    final g = await t.createGesture(kind: PointerDeviceKind.mouse);
    await g.addPointer(location: const Offset(400, 400));
    addTearDown(g.removePointer);
    await t.pumpAndSettle();
    return g;
  }

  testWidgets('arrows show with a mouse, move the row, stop at the ends', (
    t,
  ) async {
    await pump(t);
    expect(find.byKey(_right), findsNothing); // touch only: as before
    await mouse(t);
    expect(find.byKey(_left), findsNothing);
    await t.tap(find.byKey(_right));
    await t.pumpAndSettle();
    expect(row.offset, closeTo(640, 1)); // 80% of an 800 wide row
    expect(find.byKey(_left), findsOneWidget);
    for (var i = 0; i < 9 && find.byKey(_right).evaluate().isNotEmpty; i++) {
      await t.tap(find.byKey(_right));
      await t.pumpAndSettle();
    }
    expect(row.offset, row.position.maxScrollExtent);
    expect(find.byKey(_right), findsNothing);
    await t.tap(find.byKey(_left));
    await t.pumpAndSettle();
    expect(row.offset, lessThan(row.position.maxScrollExtent));
    expect(tapped, isEmpty);
  });

  testWidgets('no arrows when everything fits', (t) async {
    await pump(t, chips: 3);
    await mouse(t);
    expect(find.byKey(_left), findsNothing);
    expect(find.byKey(_right), findsNothing);
  });

  testWidgets('mouse drag moves the row without choosing a chip', (t) async {
    await pump(t);
    final g = await mouse(t);
    await g.down(t.getCenter(find.text('Chip 3')));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(-20, 0));
      await t.pump(const Duration(milliseconds: 16));
    }
    await t.pump(const Duration(milliseconds: 200));
    await g.up();
    await t.pumpAndSettle();
    expect(row.offset, greaterThan(150));
    expect(tapped, isEmpty);
  });

  testWidgets('a click with a small shake still chooses', (t) async {
    await pump(t);
    final g = await mouse(t);
    await g.down(t.getCenter(find.text('Chip 3')));
    await g.moveBy(const Offset(5, 0));
    await g.up();
    await t.pumpAndSettle();
    expect(tapped, [3]);
    expect(row.offset, 0);
  });

  testWidgets('touch swipe still works', (t) async {
    await pump(t);
    await t.drag(find.text('Chip 3'), const Offset(-200, 0));
    await t.pumpAndSettle();
    expect(row.offset, greaterThan(150));
  });
}
