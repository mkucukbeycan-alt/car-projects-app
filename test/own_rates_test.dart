// The garage's own exchange rates (owner, 2026-12-08): the car app and the
// diecast app are independent. Before the switch the old shared table is
// read; after it only the garage's own table, never `meta`.
import 'package:carprojects/own_rates.dart';
import 'package:carprojects/store.dart';
import 'package:carprojects/sync.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_money/garage_money.dart';

const uid = 'u';

Future<void> settleDown() async {
  for (var i = 0; i < 6; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late FakeFirebaseFirestore db;
  late Store st;
  DocumentReference<Map<String, dynamic>> root() =>
      db.collection('users').doc(uid);
  Future<String> meta() async =>
      '${(await root().collection('meta').get()).docs.map((d) => '${d.id}=${d.data()}').toList()}';

  setUp(() async {
    db = FakeFirebaseFirestore();
    await root().collection('meta').doc('kur').set({
      'rows': [
        {'d': '2025-01-02', 'u': 35.0, 'e': 36.0},
        {'d': '2025-01-03', 'u': 35.5, 'e': 36.5},
      ],
    });
    await root().collection('meta').doc('garage').set({'currency': 'EUR'});
    await root().collection('garage').doc('p').set({'name': '997'});
    await root().collection('garage/p/costs').doc('c1').set({
      'item': 'Pump',
      'tutar': 3500.0,
      'pb': 'TL',
      'tarih': '2025-01-02',
    });
    st = Store(uid, db: db)..syncWait = const Duration(milliseconds: 200);
    st.start();
    await settleDown();
  });

  test('before the switch: old table in use, own table filled apart', () async {
    expect(st.ownRatesOn, isFalse);
    expect(st.rates.map((r) => r.date), ['2025-01-02', '2025-01-03']);
    expect(st.garageCurrency, 'EUR');
    final before = await meta();
    st.addMissingRates([const Rate('2025-01-02', 35.0, 36.0)], own: true);
    await settleDown();
    expect(st.ownRates.single.date, '2025-01-02');
    expect(st.rates, hasLength(2), reason: 'sums still on the old table');
    expect(await meta(), before, reason: 'filling the own table leaves meta');
  });

  test('compare: same totals when the cost day matches', () async {
    st.saveRates([const Rate('2025-01-02', 35.0, 36.0)], own: true);
    await settleDown();
    final rows = compareRates(
      cars: st.cars,
      costsOf: st.costsOf,
      budgetsOf: st.budgetOf,
      old: st.sharedRates,
      own: st.ownRates,
      today: '2025-01-03',
    );
    expect(rows.single.same, isTrue);
    expect(rows.single.spentOwn, closeTo(100, 1e-9)); // 3500 TL / 35
  });

  test('compare: a missing or different cost day is shown', () async {
    st.saveRates([const Rate('2025-01-01', 34.0, 35.0)], own: true);
    await settleDown();
    var r = compareRates(
      cars: st.cars,
      costsOf: st.costsOf,
      budgetsOf: st.budgetOf,
      old: st.sharedRates,
      own: st.ownRates,
    ).single;
    expect(r.missingOwn, ['2025-01-02']);
    expect(r.same, isFalse);
    st.saveRates([const Rate('2025-01-02', 34.0, 35.0)], own: true);
    await settleDown();
    r = compareRates(
      cars: st.cars,
      costsOf: st.costsOf,
      budgetsOf: st.budgetOf,
      old: st.sharedRates,
      own: st.ownRates,
    ).single;
    expect(r.differs, ['2025-01-02']);
  });

  test(
    'after the switch: own table and settings only; meta untouched',
    () async {
      st.saveRates([const Rate('2025-01-02', 35.0, 36.0)], own: true);
      await settleDown();
      final before = await meta();
      expect(await st.switchToOwnRates(days: 1), SyncState.confirmed);
      await settleDown();
      expect(st.ownRatesOn, isTrue);
      expect(st.rates.single.date, '2025-01-02');
      expect(st.garageCurrency, 'EUR', reason: 'carried into the own settings');
      // Writes now go to the own table and settings, never meta.
      st.saveRates([...st.rates, const Rate('2025-01-06', 36.0, 37.0)]);
      st.saveGarageCurrency('USD');
      // A diecast backup replacing meta/kur no longer reaches the garage.
      await root().collection('meta').doc('kur').set({
        'rows': [
          {'d': '2020-01-01', 'u': 6.0, 'e': 7.0},
        ],
      });
      await settleDown();
      expect(st.rates.map((r) => r.date), ['2025-01-02', '2025-01-06']);
      expect(st.garageCurrency, 'USD');
      expect((await root().collection('meta').doc('garage').get()).data(), {
        'currency': 'EUR',
      });
      expect(before, contains('35.5'));
      final logs = (await root().collection('migrations').get()).docs;
      expect(logs.single.data()['kind'], 'own-rates');
    },
  );

  test('switch back: the old table is used again, own table kept', () async {
    st.saveRates([const Rate('2025-01-02', 35.0, 36.0)], own: true);
    await st.switchToOwnRates(days: 1);
    await settleDown();
    await st.undoOwnRates();
    await settleDown();
    expect(st.ownRatesOn, isFalse);
    expect(st.rates, hasLength(2));
    expect(st.ownRates, hasLength(1));
  });

  test('missing weekdays skip weekends and saved days', () {
    expect(missingWeekdays('2025-01-02', '2025-01-07', {'2025-01-03'}), [
      '2025-01-02',
      '2025-01-06',
      '2025-01-07',
    ]);
    expect(earliestCostDay(['2025', '2025-03-01', '2024-12-31']), '2024-12-31');
  });
}
