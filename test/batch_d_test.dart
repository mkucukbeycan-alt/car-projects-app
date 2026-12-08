// Batch D (UX-01 review strip, UX-02 presentation exclusion and warning,
// UX-03 no maker's logo on the vehicle drawing). In-memory data only.
import 'dart:convert';
import 'dart:io';

import 'package:carprojects/bay_picture.dart';
import 'package:carprojects/logos.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/reconcile.dart';
import 'package:carprojects/screens/build_sheet.dart';
import 'package:carprojects/screens/cars.dart';
import 'package:carprojects/screens/dossier.dart';
import 'package:carprojects/screens/inventory.dart';
import 'package:carprojects/screens/maint_review.dart';
import 'package:carprojects/screens/review_strip.dart';
import 'package:carprojects/screens/showcase.dart';
import 'package:carprojects/screens/wish_review.dart';
import 'package:carprojects/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Db implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

CarPhoto photo(
  String id,
  String role,
  String when, {
  bool leaveOut = false,
  String caption = '',
}) => CarPhoto(id, {
  'url': 'https://x/$id.jpg',
  'role': role,
  'tarih': when,
  'system': 'Engine',
  'items': ['b1'],
  'caption': caption,
  'leaveOut': ?(leaveOut ? true : null),
});

Store store({List<CarPhoto> photos = const []}) {
  final st = Store('u', db: _Db());
  st.carsLoaded = true;
  // Written for the full app (Settings > Show everything on).
  st.garageSettings = const {'showAll': true};
  st.cars = [
    Car('p', {
      'name': 'Porsche 997.1',
      'make': 'Porsche',
      'model': '997',
      'year': 2007,
      'bay': 'body:sports',
    }),
    Car('m', {'name': "74' Mustang II", 'make': 'Ford', 'year': 1974}),
  ];
  st.build['p'] = [
    BuildItem('b1', {'name': 'Air oil separator', 'system': 'Engine'}),
  ];
  st.photos['p'] = [...photos];
  return st;
}

Future<void> show(
  WidgetTester t,
  Store st,
  Widget page, {
  double h = 1600,
}) async {
  await t.binding.setSurfaceSize(Size(420, h));
  await t.pumpWidget(
    StoreScope(
      store: st,
      child: MaterialApp(home: page),
    ),
  );
  await t.pump();
}

void main() {
  setUpAll(() {
    final raw =
        jsonDecode(File('assets/logos/brands.json').readAsStringSync()) as List;
    Logos.setBrands([for (final m in raw) Brand(m['n'], m['s'])]);
  });

  group('UX-03 no logo on the drawing, logo kept on the cards', () {
    testWidgets('body-style drawing has no badge', (t) async {
      final st = store();
      expect(bayOf(st.cars.first).$1, 'body');
      expect(Logos.forCar('', 'Porsche'), isNotNull);
      await show(
        t,
        st,
        Scaffold(
          body: SizedBox(
            width: 400,
            height: 200,
            child: BayPicture(st.cars.first),
          ),
        ),
      );
      expect(t.takeException(), isNull);
      expect(find.byType(LogoBadge), findsNothing);
    });

    testWidgets('dossier: logo on the information card, not the drawing', (
      t,
    ) async {
      final st = store();
      await show(t, st, const DossierPage(carId: 'p'), h: 2400);
      expect(t.takeException(), isNull);
      expect(find.byType(LogoBadge), findsWidgets);
      expect(find.byType(BayPicture), findsWidgets);
      expect(
        find.descendant(
          of: find.byType(BayPicture),
          matching: find.byType(LogoBadge),
        ),
        findsNothing,
      );
    });

    testWidgets('garage plaque keeps its logo', (t) async {
      final st = store();
      await show(t, st, const CarsPage(), h: 1400);
      expect(t.takeException(), isNull);
      expect(find.byType(LogoBadge), findsWidgets);
      expect(find.byType(BayPicture), findsWidgets);
      expect(
        find.descendant(
          of: find.byType(BayPicture),
          matching: find.byType(LogoBadge),
        ),
        findsNothing,
      );
    });
  });

  group('UX-02 photos left out of presentation', () {
    test('stored only when on; read back; kept by later edits', () {
      final on = photo('a', 'Before', '2025-01-01', leaveOut: true);
      final off = photo('b', 'After', '2025-06-01');
      expect(on.leaveOut, isTrue);
      expect(off.leaveOut, isFalse);
      expect(photoData(on)['leaveOut'], isTrue);
      expect(photoData(off).containsKey('leaveOut'), isFalse);
      // A later save (e.g. tagging a part) keeps the choice.
      final again = CarPhoto('a', {
        ...photoData(on),
        'items': ['b1', 'b2'],
      });
      expect(again.leaveOut, isTrue);
    });

    test('presentation skips it and never pairs a replacement', () {
      final st = store(
        photos: [
          photo('plate', 'Before', '2025-01-01', leaveOut: true),
          photo('after', 'After', '2025-06-01'),
        ],
      );
      final car = st.cars.first;
      final owner = showcaseOf(st, car).values.expand((x) => x).toList();
      expect(owner.single.before?.id, 'plate');
      expect(owner.single.after?.id, 'after');
      final shown = showcaseOf(
        st,
        car,
        presentation: true,
      ).values.expand((x) => x).toList();
      expect(shown.single.before, isNull);
      expect(shown.single.after?.id, 'after');
      final ids = [
        for (final p in shown) ...[?p.before?.id, ?p.after?.id],
      ];
      expect(ids, isNot(contains('plate')));
    });

    test('a left-out "after" leaves the before alone, not paired', () {
      final st = store(
        photos: [
          photo('b', 'Before', '2025-01-01'),
          photo('a1', 'After', '2025-03-01'),
          photo('a2', 'After', '2025-06-01', leaveOut: true),
        ],
      );
      final shown = showcaseOf(
        st,
        st.cars.first,
        presentation: true,
      ).values.expand((x) => x).toList();
      // The newest after is left out; the older one of the same part is
      // used: same part, so still a true pair.
      expect(shown.single.before?.id, 'b');
      expect(shown.single.after?.id, 'a1');
    });

    test('warning names what is shown, never shown, and the count', () {
      final w0 = presentationWarning(0);
      expect(w0, contains('Nothing is blurred'));
      expect(w0, contains('number plate'));
      expect(w0, contains('never displayed'));
      expect(w0, contains('Leave out of presentation'));
      expect(presentationWarning(1), contains('1 photo is left out'));
      expect(presentationWarning(3), contains('3 photos are left out'));
    });

    testWidgets('Present asks first, with the warning; cancel stays', (
      t,
    ) async {
      final st = store(
        photos: [photo('plate', 'Before', '2025-01-01', leaveOut: true)],
      );
      await show(t, st, const ShowcasePage(carId: 'p'));
      expect(find.text('NOT IN PRESENTATION'), findsOneWidget);
      await t.tap(find.text('Present'));
      await t.pumpAndSettle();
      expect(find.text('Before you present'), findsOneWidget);
      expect(find.textContaining('1 photo is left out'), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(find.text('Before you present'), findsNothing);
      expect(find.text('Before & after'), findsOneWidget);
    });

    testWidgets('presentation shows none of the left-out photos', (t) async {
      final st = store(
        photos: [
          photo('plate', 'Before', '2025-01-01', leaveOut: true),
          photo('ok', 'After', '2025-06-01'),
        ],
      );
      await show(t, st, const ShowcasePage(carId: 'p', presentation: true));
      expect(t.takeException(), isNull);
      expect(find.text('NOT IN PRESENTATION'), findsNothing);
      expect(find.text('BEFORE'), findsNothing);
      expect(find.text('AFTER'), findsOneWidget);
    });

    testWidgets('photo switch saves, logs the change, keeps other fields', (
      t,
    ) async {
      final db = FakeFirebaseFirestore();
      final st = Store('u', db: db)
        ..carsLoaded = true
        ..cars = store().cars;
      final p = photo('a', 'Before', '2025-01-01', caption: 'Rear plate');
      await db.doc('users/u/garage/p/photos/${p.id}').set(photoData(p));
      await show(t, st, PhotoPage(car: st.cars.first, photo: p), h: 2400);
      await t.tap(find.text('Leave out of presentation'));
      await t.pump();
      await t.ensureVisible(find.text('Save'));
      await t.tap(find.text('Save'));
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await t.pump();
      final car = db.collection('users/u/garage').doc('p');
      final saved = (await t.runAsync(
        () => car.collection('photos').doc('a').get(),
      ))!.data()!;
      expect(saved['leaveOut'], isTrue);
      expect(saved['caption'], 'Rear plate');
      expect(saved['url'], 'https://x/a.jpg');
      final notes = (await t.runAsync(() => car.collection('notes').get()))!;
      expect(
        [for (final d in notes.docs) d['title']],
        ['Left photo "Rear plate" out of presentation'],
      );
    });

    testWidgets('switching it back off removes the flag and logs it', (
      t,
    ) async {
      final db = FakeFirebaseFirestore();
      final st = Store('u', db: db)
        ..carsLoaded = true
        ..cars = store().cars;
      final p = photo('a', 'Before', '2025-01-01', leaveOut: true);
      await db.doc('users/u/garage/p/photos/${p.id}').set(photoData(p));
      await show(t, st, PhotoPage(car: st.cars.first, photo: p), h: 2400);
      await t.tap(find.text('Leave out of presentation'));
      await t.pump();
      await t.ensureVisible(find.text('Save'));
      await t.tap(find.text('Save'));
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      final car = db.collection('users/u/garage').doc('p');
      final saved = (await t.runAsync(
        () => car.collection('photos').doc('a').get(),
      ))!.data()!;
      expect(saved.containsKey('leaveOut'), isFalse);
      final notes = (await t.runAsync(() => car.collection('notes').get()))!;
      expect(
        [for (final d in notes.docs) d['title']].single,
        startsWith('Put a photo of'),
      );
    });

    testWidgets('saving without touching the switch logs nothing', (t) async {
      final db = FakeFirebaseFirestore();
      final st = Store('u', db: db)
        ..carsLoaded = true
        ..cars = store().cars;
      final p = photo('a', 'Before', '2025-01-01', leaveOut: true);
      await db.doc('users/u/garage/p/photos/${p.id}').set(photoData(p));
      await show(t, st, PhotoPage(car: st.cars.first, photo: p), h: 2400);
      await t.ensureVisible(find.text('Save'));
      await t.tap(find.text('Save'));
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      final car = db.collection('users/u/garage').doc('p');
      final saved = (await t.runAsync(
        () => car.collection('photos').doc('a').get(),
      ))!.data()!;
      expect(saved['leaveOut'], isTrue);
      final notes = (await t.runAsync(() => car.collection('notes').get()))!;
      expect(notes.docs, isEmpty);
    });
  });

  group('UX-01 review strip on the dossier', () {
    Store withFlags() {
      final st = store();
      st.wish['p'] = [
        WishItem('w1', {'title': 'Oil top-up 0.5 L done', 'status': 'Open'}),
      ];
      st.budgets['p'] = [
        Budget('bl', {'item': 'Paint', 'tutar': 100, 'pb': 'USD'}),
      ];
      st.costs['m'] = [
        Cost('c1', {'item': 'Mega fuse 175A x2', 'tutar': 10.53, 'pb': 'USD'}),
      ];
      return st;
    }

    test('one helper for the report and the strip; zero lists left out', () {
      final st = withFlags();
      final p = carReviewFlags(st, st.cars.first);
      final kinds = [for (final f in p) f.$1];
      expect(kinds, contains(ReviewKind.pricedNoWork));
      expect(kinds, isNot(contains(ReviewKind.purchases)));
      expect(kinds, isNot(contains(ReviewKind.duplicates)));
      final m = carReviewFlags(st, st.cars.last);
      expect([for (final f in m) f.$1], [ReviewKind.purchases]);
      expect(m.single.$3, 1);
      // The report's queue reads the same numbers.
      final q = reviewQueue(
        wishes: st.wishOf('p'),
        maint: st.maintOf('p'),
        budgets: st.budgetOf('p'),
        unlinkedPurchases: 0,
      );
      for (final (_, label, n) in p) {
        expect(q[label], n, reason: label);
      }
    });

    test('each list opens its existing page, for this car', () {
      final car = Car('m', {'name': "74' Mustang II"});
      expect(reviewPageOf(ReviewKind.readsDone, car), isA<MaintReviewPage>());
      expect(reviewPageOf(ReviewKind.oldTicks, car), isA<MaintReviewPage>());
      expect(
        reviewPageOf(ReviewKind.duplicates, car),
        isA<DuplicateReviewPage>(),
      );
      final u = reviewPageOf(ReviewKind.purchases, car);
      expect(u, isA<UnlinkedPurchasesPage>());
      expect((u as UnlinkedPurchasesPage).carId, car.id);
    });

    testWidgets('hidden when clear', (t) async {
      final st = store();
      await show(t, st, const DossierPage(carId: 'p'), h: 2400);
      expect(find.text('TO REVIEW ON THIS CAR'), findsNothing);
    });

    testWidgets('shown with counts; one tap opens the filtered list', (
      t,
    ) async {
      final st = withFlags();
      await show(t, st, const DossierPage(carId: 'm'), h: 2400);
      expect(find.text('TO REVIEW ON THIS CAR'), findsOneWidget);
      expect(
        find.text('Purchases not linked to a part or the shelf (1)'),
        findsOneWidget,
      );
      final before = (st.wish['m'] ?? []).length;
      await t.tap(find.byKey(const ValueKey('review-purchases')));
      await t.pumpAndSettle();
      expect(find.text('Purchases not linked (1)'), findsOneWidget);
      // Opened filtered to this car: its chip is picked.
      final chip = t.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, st.cars.last.title),
      );
      expect(chip.selected, isTrue);
      expect(find.textContaining('Mega fuse'), findsOneWidget);
      // Nothing changed by opening it.
      expect((st.wish['m'] ?? []).length, before);
      expect(st.costsOf('m').single.inv, '');
    });
  });
}
