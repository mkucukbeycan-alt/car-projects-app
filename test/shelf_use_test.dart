// v0.24.4 (owner, 2026-12-08): shelf items in use. Money is decided at
// purchase; an optional per-use charge moves part of a GARAGE cost onto a
// car, counted once (car totals add it, garage totals leave it out).
import 'package:carprojects/calc.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/plan.dart';
import 'package:carprojects/privacy.dart';
import 'package:carprojects/screens/workshop.dart';
import 'package:carprojects/shelf.dart';
import 'package:carprojects/store.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_money/garage_money.dart';
import 'package:material_ui/material_ui.dart';

Future<void> settleDown() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

const rates = [Rate('2025-01-02', 40, 42), Rate('2025-06-02', 41, 43)];

ShelfItem oil(List<Map<String, dynamic>> uses) => ShelfItem('oil', {
  'name': 'Bulk engine oil',
  'costCar': garageLedger,
  'cost': 'g1',
  'uses': uses,
});

final g1 = GarageCost('g1', {
  'item': 'Engine oil 20 L',
  'kind': 'Consumables',
  'tutar': 4000.0,
  'pb': 'TL',
  'tarih': '2025-07-01',
});

Future<(FakeFirebaseFirestore, Store)> garage() async {
  final db = FakeFirebaseFirestore();
  final u = db.collection('users').doc('u');
  await u.collection('garage').doc('p').set({'name': '997', 'ord': 1});
  await u.collection('garage').doc('m').set({'name': 'Mustang', 'ord': 2});
  await u.collection('gcosts').doc('g1').set({
    'item': 'Engine oil 20 L',
    'kind': 'Consumables',
    'tutar': 4000.0,
    'pb': 'TL',
    'tarih': '2025-07-01',
  });
  await u.collection('shelf').doc('oil').set({
    'name': 'Bulk engine oil',
    'costCar': garageLedger,
    'cost': 'g1',
  });
  await u.collection('shelf').doc('gyeon').set({
    'name': 'Gyeon plastic care',
    'costCar': garageLedger,
    'cost': 'g1',
  });
  final st = Store('u', db: db)
    ..syncWait = const Duration(milliseconds: 300)
    ..serverGet = (q) => q.get();
  st.start();
  await settleDown();
  return (db, st);
}

void main() {
  group('charges, counted once', () {
    test('charges show on the car and leave the garage totals', () {
      final x = oil([
        {'id': 'a', 'tarih': '2025-08-01', 'car': 'p', 'charge': 1000.0},
        {'id': 'b', 'tarih': '2025-09-01', 'car': 'm'},
      ]);
      expect(chargesByGarageCost([x]), {'g1': 1000.0});
      final onP = chargedCostsOf('p', [x], [g1]);
      expect(onP, hasLength(1));
      expect(onP.single.tutar, 1000.0);
      expect(onP.single.tarih, '2025-07-01'); // the purchase day
      expect(onP.single.type, CostType.maintenance);
      expect(chargedCostsOf('m', [x], [g1]), isEmpty);
      expect(chargeLeft(g1, [x]), 3000.0);
      expect(chargeLeft(g1, [x], item: 'oil', exceptUse: 'a'), 4000.0);

      final m = Money(rates.toList(), today: '2025-12-31');
      final before = garageTotals([g1], m).all.tl;
      final after = garageTotals([g1], m, charged: {'g1': 1000.0}).all.tl;
      expect(before, 4000.0);
      expect(after, 3000.0);
      final car = Car('p', {'name': '997', 'currency': 'EUR'});
      final t = carTotals(car, onP, const [], m);
      expect(t.all.tl, 1000.0);
      expect(after + t.all.tl, before); // counted once
    });

    test('the charge is private', () {
      final d = withoutPrivate('shelf', {
        'name': 'x',
        'uses': [
          {'id': 'a', 'car': 'p', 'charge': 5.0, 'note': 'half'},
        ],
      });
      expect((d['uses'] as List).single, {
        'id': 'a',
        'car': 'p',
        'note': 'half',
      });
    });
  });

  group('saveShelfUse on the database', () {
    test('a use without a charge, then a charge that fits', () async {
      final (db, st) = await garage();
      final a = await st.saveShelfUse('oil', {
        'tarih': '2025-08-01',
        'car': 'm',
        'note': 'top-up 0,5 L',
      });
      expect(a.ok, isTrue, reason: a.message);
      final b = await st.saveShelfUse('oil', {
        'tarih': '2025-09-01',
        'car': 'p',
        'charge': 2500.0,
        'type': 'maintenance',
      });
      expect(b.ok, isTrue, reason: b.message);
      final d = (await db.doc('users/u/shelf/oil').get()).data()!;
      final uses = ShelfItem('oil', d).uses;
      expect(uses, hasLength(2));
      expect(uses.first.charge, isNull);
      expect(uses.last.charge, 2500.0);
      expect((await db.doc('users/u/gcosts/g1').get()).data()!['tutar'], 4000);
    });

    test(
      'charges of one garage cost across shelf items cannot exceed it',
      () async {
        final (db, st) = await garage();
        final a = await st.saveShelfUse('oil', {
          'tarih': '2025-08-01',
          'car': 'p',
          'charge': 3000.0,
        });
        expect(a.ok, isTrue, reason: a.message);
        final b = await st.saveShelfUse('gyeon', {
          'tarih': '2025-08-02',
          'car': 'm',
          'charge': 1500.0,
        });
        expect(b.ok, isFalse);
        expect(b.message, contains('left to charge'));
        final d = (await db.doc('users/u/shelf/gyeon').get()).data()!;
        expect(ShelfItem('gyeon', d).uses, isEmpty);
        // Editing the same use may reuse its own part.
        final id = ShelfItem(
          'oil',
          (await db.doc('users/u/shelf/oil').get()).data()!,
        ).uses.single.id;
        final c = await st.saveShelfUse('oil', {
          'id': id,
          'tarih': '2025-08-01',
          'car': 'p',
          'charge': 4000.0,
        });
        expect(c.ok, isTrue, reason: c.message);
        final r = await st.saveShelfUse('oil', {
          'id': id,
          'car': 'p',
        }, remove: true);
        expect(r.ok, isTrue, reason: r.message);
        expect(
          ShelfItem(
            'oil',
            (await db.doc('users/u/shelf/oil').get()).data()!,
          ).uses,
          isEmpty,
        );
      },
    );

    test('a shelf item bought on a car ledger cannot be charged', () async {
      final (db, st) = await garage();
      await db.doc('users/u/shelf/febi').set({
        'name': 'Febi 06161',
        'costCar': 'p',
        'cost': 'c9',
      });
      await settleDown();
      final r = await st.saveShelfUse('febi', {
        'tarih': '2025-08-01',
        'car': 'p',
        'charge': 10.0,
      });
      expect(r.ok, isFalse);
      final ok = await st.saveShelfUse('febi', {
        'tarih': '2025-08-01',
        'car': 'p',
      });
      expect(ok.ok, isTrue, reason: ok.message);
    });

    test('used up and back on the shelf', () async {
      final (db, st) = await garage();
      st.setShelfUsedUp('gyeon', '2025-10-01');
      await settleDown();
      expect(
        (await db.doc('users/u/shelf/gyeon').get()).data()!['usedUp'],
        '2025-10-01',
      );
      st.setShelfUsedUp('gyeon', '');
      await settleDown();
      expect(
        (await db.doc('users/u/shelf/gyeon').get()).data()!.containsKey(
          'usedUp',
        ),
        isFalse,
      );
    });
  });

  group('moving between parts and the shelf', () {
    test('a part becomes a shelf item with the same id and purchase', () async {
      final (db, st) = await garage();
      await db.doc('users/u/garage/p/costs/c1').set({
        'item': 'Gojo Cila Süngeri',
        'tutar': 120.0,
        'pb': 'TL',
        'tarih': '2025-08-01',
      });
      await db.doc('users/u/inventory/i1').set({
        'name': 'Gojo Cila Süngeri',
        'state': 'In stock',
        'costCar': 'p',
        'cost': 'c1',
        'location': 'Shelf B',
      });
      await settleDown();
      final i = st.items.firstWhere((i) => i.id == 'i1');
      expect(await st.moveItemToShelf(i, kind: 'Cleaner'), '');
      await settleDown();
      expect((await db.doc('users/u/inventory/i1').get()).exists, isFalse);
      final sh = (await db.doc('users/u/shelf/i1').get()).data()!;
      expect(sh['costCar'], 'p');
      expect(sh['cost'], 'c1');
      expect(sh['place'], 'Shelf B');
      expect(
        (await db.doc('users/u/garage/p/costs/c1').get()).data()!['inv'],
        'shelf',
      );
      // And back.
      final x = st.shelf.firstWhere((x) => x.id == 'i1');
      expect(await st.moveShelfToParts(x), '');
      await settleDown();
      expect((await db.doc('users/u/shelf/i1').get()).exists, isFalse);
      expect(
        (await db.doc('users/u/inventory/i1').get()).data()!['cost'],
        'c1',
      );
      expect(
        (await db.doc('users/u/garage/p/costs/c1').get()).data()!.containsKey(
          'inv',
        ),
        isFalse,
      );
    });

    test('a fitted part or a garage-bought shelf item does not move', () async {
      final (db, st) = await garage();
      await db.doc('users/u/inventory/i2').set({
        'name': 'Fitted thing',
        'state': 'Fitted',
        'carId': 'p',
      });
      await settleDown();
      final i = st.items.firstWhere((i) => i.id == 'i2');
      expect(await st.moveItemToShelf(i), isNotEmpty);
      final x = st.shelf.firstWhere((x) => x.id == 'oil');
      expect(await st.moveShelfToParts(x), isNotEmpty);
    });
  });

  testWidgets('shelf editor shows uses; the use page offers the charge', (
    t,
  ) async {
    t.view.physicalSize = const Size(1236, 2700);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    late Store st;
    await t.runAsync(() async {
      final (_, s) = await garage();
      st = s;
      await st.saveShelfUse('oil', {
        'tarih': '2025-08-01',
        'car': 'p',
        'note': 'top-up',
        'charge': 500.0,
      });
      await settleDown();
    });
    final x = st.shelf.firstWhere((x) => x.id == 'oil');
    await t.pumpWidget(
      MaterialApp(
        home: StoreScope(
          store: st,
          child: ShelfEditor(item: x),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('USED ON CARS'), findsOneWidget);
    expect(find.textContaining('top-up'), findsOneWidget);
    expect(find.textContaining('to the car'), findsOneWidget);
    await t.tap(find.text('Used on a car…'));
    await t.pumpAndSettle();
    expect(find.text('CHARGE TO THIS CAR (OPTIONAL)'), findsOneWidget);
    expect(find.textContaining('Blank: stays a garage cost'), findsOneWidget);
  });
}
