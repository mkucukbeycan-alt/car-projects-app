// Owner 2026-12-17: car details could not be changed from the simple Home.
// The facts panel now opens both editors.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/screens/dossier.dart';
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Db implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  Store store() {
    final st = Store('u', db: _Db());
    st.carsLoaded = true;
    st.cars = [
      Car('p', {
        'name': 'Porsche 911',
        'year': 2007,
        'generation': '997.1',
        'color': 'British Racing Green Metallic',
        'plate': '06 ABC 123',
        'spec': [
          {'key': 'Engine', 'factory': '3.8 flat-six'},
          {'key': 'Gearbox', 'factory': 'Tiptronic S'},
        ],
      }),
    ];
    return st;
  }

  Future<Store> pump(WidgetTester t) async {
    final st = store();
    t.view.physicalSize = const Size(420, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      StoreScope(
        store: st,
        child: MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [IdPanel(car: st.cars.first, compact: true)],
            ),
          ),
        ),
      ),
    );
    return st;
  }

  testWidgets('Home facts show an Edit car details button with two doors', (
    t,
  ) async {
    await pump(t);
    expect(find.text('Edit car details'), findsOneWidget);
    await t.tap(find.text('Edit car details'));
    await t.pumpAndSettle();
    expect(find.text('Change car details'), findsOneWidget);
    expect(find.text('Name, year, colour, plate, km, photo'), findsOneWidget);
    expect(find.text('Engine, gearbox, body, drive'), findsOneWidget);
  });

  testWidgets('tapping the facts opens the same choice', (t) async {
    await pump(t);
    await t.tap(find.text('British Racing Green Metallic'));
    await t.pumpAndSettle();
    expect(find.text('Change car details'), findsOneWidget);
  });

  testWidgets('the dossier (not compact) has no edit button', (t) async {
    final st = store();
    t.view.physicalSize = const Size(420, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      StoreScope(
        store: st,
        child: MaterialApp(
          home: Scaffold(
            body: ListView(children: [IdPanel(car: st.cars.first)]),
          ),
        ),
      ),
    );
    expect(find.text('Edit car details'), findsNothing);
  });
}
