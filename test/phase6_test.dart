// Phase 6 (ADR-6): Factory vs now references records and evidence.
import 'package:carprojects/integrity.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/screens/spec.dart';
import 'package:carprojects/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Db implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

final rwd = {
  'key': 'Drive',
  'factory': 'AWD (C4S)',
  'now': 'RWD',
  'tarih': '2024',
  'parts': ['b-diff', 'b-shafts', 'b-transfer'],
  'evidence': ['doc:d-codes', 'photo:p1'],
};

Store store({bool removeShafts = false}) {
  final st = Store('u', db: _Db());
  st.carsLoaded = true;
  st.cars = [
    Car('p', {
      'name': '997',
      'spec': [rwd],
    }),
  ];
  st.build['p'] = [
    BuildItem('b-diff', {'name': 'Front differential', 'place': 'Not fitted'}),
    if (!removeShafts)
      BuildItem('b-shafts', {
        'name': 'Front drive shafts',
        'place': 'Not fitted',
      }),
    BuildItem('b-transfer', {
      'name': 'Viscous coupling (transfer)',
      'place': 'Off the car',
      'number': '997.348.011.00',
    }),
  ];
  st.docs['p'] = [
    CarDoc('d-codes', {'kind': 'Spec sheet', 'title': 'Option codes'}),
    CarDoc('d-vin', {'kind': 'Spec sheet', 'title': 'VIN decode'}),
  ];
  st.photos['p'] = [
    CarPhoto('p1', {'url': 'u', 'caption': 'Front axle without shafts'}),
  ];
  return st;
}

void main() {
  test('a spec line keeps several records and its evidence', () {
    final l = SpecLine(rwd);
    expect(l.parts, hasLength(3));
    expect(l.evidence, ['doc:d-codes', 'photo:p1']);
    expect(SpecLine(l.toMap()).toMap(), l.toMap());
    // An old line without references saves exactly as before.
    expect(SpecLine({'key': 'Colour', 'factory': 'Black'}).toMap().keys, [
      'key',
      'factory',
      'now',
      'tarih',
      'note',
    ]);
  });

  test('removing a referenced record shows in the reference checker', () {
    expect(brokenLinks(store()), isEmpty);
    final b = brokenLinks(store(removeShafts: true));
    expect(b.map((x) => (x.from, x.link)), [
      ('Factory vs now: Drive', 'part b-shafts'),
    ]);
    expect(evidenceExists(store(), 'p', 'doc:d-vin'), isTrue);
    expect(evidenceExists(store(), 'p', 'doc:gone'), isFalse);
  });

  testWidgets('Factory vs now shows Now from the records and the papers', (
    t,
  ) async {
    final st = store();
    t.view.physicalSize = const Size(1200, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      StoreScope(
        store: st,
        child: const MaterialApp(home: FactoryVsNowPage(carId: 'p')),
      ),
    );
    expect(find.text('RWD'), findsOneWidget);
    expect(
      find.textContaining('Front differential · Not fitted'),
      findsOneWidget,
    );
    expect(find.textContaining('997.348.011.00'), findsOneWidget);
    expect(find.text('Document: Option codes'), findsOneWidget);
    expect(find.text('Photo: Front axle without shafts'), findsOneWidget);
    // Spec sheets already in Documents are the factory papers: no upload.
    expect(find.text('FACTORY PAPERS'), findsOneWidget);
  });
}
