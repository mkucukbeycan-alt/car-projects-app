// Nothing hides behind the phone's own buttons (owner UAT 2026-12-10:
// Samsung three-button bar covered Take photo / From gallery).
import 'package:carprojects/main.dart' show appFrame;
import 'package:carprojects/models.dart';
import 'package:carprojects/screens/build_sheet.dart';
import 'package:carprojects/screens/photos_tab.dart';
import 'package:carprojects/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Db implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  const bar = 48.0; // the phone's button bar, drawn over the app

  Future<void> phone(WidgetTester t, Widget home, {bool keyboard = false}) {
    t.view.physicalSize = const Size(400, 800);
    t.view.devicePixelRatio = 1;
    t.view.viewPadding = const FakeViewPadding(bottom: bar);
    t.view.padding = FakeViewPadding(bottom: keyboard ? 0 : bar);
    if (keyboard) t.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(t.view.reset);
    return t.pumpWidget(MaterialApp(builder: appFrame, home: home));
  }

  testWidgets('photo evidence buttons sit above the phone bar', (t) async {
    final st = Store('u', db: _Db());
    st.carsLoaded = true;
    final car = Car('c', {'name': "74' Ford Mustang II", 'make': 'Ford'});
    st.cars = [car];
    await phone(
      t,
      StoreScope(
        store: st,
        child: Builder(
          builder: (c) => Scaffold(
            body: TextButton(
              onPressed: () => quickPhoto(c, car),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    for (final b in ['Take photo', 'From gallery (many)']) {
      final r = t.getRect(
        find.ancestor(
          of: find.text(b),
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      );
      expect(r.bottom, lessThanOrEqualTo(800 - bar), reason: b);
    }
  });

  testWidgets('the last line of a page sits above the phone bar', (t) async {
    await phone(
      t,
      Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (var i = 0; i < 40; i++) Text('line $i'),
            FilledButton(onPressed: () {}, child: const Text('Save')),
          ],
        ),
      ),
    );
    await t.dragUntilVisible(
      find.text('Save'),
      find.byType(ListView),
      const Offset(0, -300),
    );
    await t.pumpAndSettle();
    await t.drag(find.byType(ListView), const Offset(0, -2000));
    await t.pumpAndSettle();
    expect(t.getRect(find.text('Save')).bottom, lessThanOrEqualTo(800 - bar));
  });

  testWidgets('with the keyboard up nothing extra is added', (t) async {
    await phone(
      t,
      const Scaffold(body: SizedBox.expand(key: ValueKey('body'))),
      keyboard: true,
    );
    // Scaffold leaves room for the keyboard only, not keyboard + bar.
    expect(t.getRect(find.byKey(const ValueKey('body'))).bottom, 800 - 300);
  });

  testWidgets('photo details: Save is pinned above the phone bar', (t) async {
    // Owner UAT 2026-12-11: with many parts to tag, Save was at the end of
    // the list and behind the phone's bar.
    final st = Store('u', db: _Db());
    st.carsLoaded = true;
    final car = Car('c', {'name': '997', 'make': 'Porsche'});
    st.cars = [car];
    st.build['c'] = [
      for (var i = 0; i < 60; i++)
        BuildItem('b$i', {'unit': 'Engine', 'name': 'Part $i'}),
    ];
    final p = CarPhoto('x', {'url': 'https://x/x.jpg', 'role': 'Condition'});
    await phone(
      t,
      StoreScope(
        store: st,
        child: PhotoPage(car: car, photo: p),
      ),
    );
    await t.pump();
    final save = find.byKey(const ValueKey('photo-page-save'));
    expect(save, findsOneWidget);
    final r = t.getRect(save);
    expect(r.top, greaterThan(400)); // at the bottom, no scrolling needed
    expect(r.bottom, lessThanOrEqualTo(800 - bar));
  });
}
