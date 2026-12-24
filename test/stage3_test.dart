// Stage 3 (owner go 2026-12-08 11:13Z, board doc 35): parts readiness
// (DB-2), prerequisites, parts fitted/removed in Work done (R4), part
// history (R5) and garage-cost parts. Each board criterion of proposal §8
// has a test here; scenarios S1–S7 follow the proposal §1.
import 'dart:math';

import 'package:carprojects/allocation.dart';
import 'package:carprojects/edit.dart';
import 'package:carprojects/integrity.dart';
import 'package:carprojects/inventory.dart' show unlinkedPurchases;
import 'package:carprojects/protect.dart';
import 'package:carprojects/reimport.dart' show XlKind, refKey;
import 'package:carprojects/screens/inventory.dart'
    show ItemPage, takeOffChoices;
import 'package:carprojects/screens/jobs.dart' show JobEditor;
import 'package:carprojects/screens/notebook.dart';
import 'package:carprojects/screens/readiness_view.dart';
import 'package:carprojects/job_parts.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/part_history.dart';
import 'package:carprojects/readiness.dart';
import 'package:carprojects/shelf.dart';
import 'package:carprojects/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const uid = 'u';

Future<void> settleDown() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

CollectionReference<Map<String, dynamic>> col(
  FakeFirebaseFirestore db,
  String name,
) => db.collection('users').doc(uid).collection(name);

DocumentReference<Map<String, dynamic>> carDoc(
  FakeFirebaseFirestore db,
  String c,
) => col(db, 'garage').doc(c);

/// Two cars (997 in EUR, Mustang in USD) with a build sheet, a garage
/// purchase of 10 trim clips, a car purchase of two fog lights, and the
/// strut job's parts.
Future<(FakeFirebaseFirestore, Store)> garage() async {
  final db = FakeFirebaseFirestore();
  await carDoc(db, 'p').set({'name': '997', 'currency': 'EUR', 'ord': 1});
  await carDoc(db, 'm').set({'name': 'Mustang', 'currency': 'USD', 'ord': 2});
  final build = carDoc(db, 'p').collection('build');
  for (final (id, name) in [
    ('fogL', 'Fog light left'),
    ('fogR', 'Fog light right'),
    ('strutFL', 'Front left strut'),
    ('mountFL', 'Front left strut mount'),
    ('dustFL', 'Front left dust cover'),
    ('trim', 'Door trim'),
  ]) {
    await build.doc(id).set({
      'unit': 'Body',
      'name': name,
      'place': 'Fitted',
      'number': id == 'mountFL' ? '997.343.511' : '',
    });
  }
  await carDoc(db, 'm').collection('build').doc('mtrim').set({
    'unit': 'Body',
    'name': 'Door trim',
    'place': 'Fitted',
  });
  // Fog lights bought for the 997 (car ledger), 2 pieces.
  await carDoc(db, 'p').collection('costs').doc('fogs').set({
    'item': 'LED fog lights pair',
    'tutar': 100.01,
    'pb': 'EUR',
    'tarih': '2026-05-02',
    'inv': 'parts',
  });
  for (final (id, u) in [('fog1', 50.0), ('fog2', 50.01)]) {
    await col(db, 'inventory').doc(id).set({
      'name': 'LED fog light',
      'partNo': 'MM-FOG',
      'state': 'In stock',
      'costCar': 'p',
      'cost': 'fogs',
      'unitCost': u,
      'pb': 'EUR',
      'createdAt': '2026-05-02',
    });
  }
  // Trim clips bought for the garage (not for one car), 10 pieces.
  await col(db, 'gcosts').doc('clips').set({
    'item': 'Trim clips x10',
    'kind': 'Consumables',
    'tutar': 10.0,
    'pb': 'USD',
    'tarih': '2026-04-01',
  });
  for (var k = 0; k < 10; k++) {
    await col(db, 'inventory').doc('clip$k').set({
      'name': 'Trim clip',
      'partNo': 'W701',
      'state': 'In stock',
      'costCar': garageLedger,
      'cost': 'clips',
      'unitCost': 1.0,
      'pb': 'USD',
      'createdAt': '2026-04-01',
    });
  }
  // These tests drive the full app (Settings > Show everything on).
  await col(db, 'garageSettings').doc('main').set({'showAll': true});
  final st = Store(uid, db: db)
    ..syncWait = const Duration(milliseconds: 300)
    ..serverGet = (q) => q.get();
  st.start();
  await settleDown();
  return (db, st);
}

Map<String, dynamic> job(
  String title,
  String date,
  List<Map<String, dynamic>> parts, {
  List<Map<String, dynamic>> lines = const [],
}) => {
  'tarih': date,
  'title': title,
  'type': 'maintenance',
  'lines': lines,
  'parts': parts,
};

Map<String, dynamic> fit(String e, String item, String slot) => {
  'e': e,
  'act': 'fitted',
  'item': item,
  'slot': slot,
};

Map<String, dynamic> off(
  String e,
  String slot,
  String fate, {
  String item = '',
}) => {
  'e': e,
  'act': 'removed',
  'slot': slot,
  'fate': fate,
  if (item.isNotEmpty) 'item': item,
};

Future<Item> item(FakeFirebaseFirestore db, String id) async =>
    Item(id, (await col(db, 'inventory').doc(id).get()).data()!);

Future<Map<String, dynamic>> jobData(
  FakeFirebaseFirestore db,
  String car,
  String id,
) async => (await carDoc(db, car).collection('jobs').doc(id).get()).data()!;

double sharesOf(Map<String, dynamic> j, String cid) => jobShare(j, cid, 0);

void main() {
  group('Part history chronology (R5, Gemini check 5)', () {
    Item it(List<Map<String, dynamic>> h, {String state = 'In stock'}) =>
        Item('x', {'state': state, 'createdAt': '2026-03-10', 'history': h});

    test('baseline: an item without history keeps its state', () {
      final i = Item('x', {'state': 'In stock', 'createdAt': '2026-03-10'});
      final r = appendEvents(i, const []);
      expect(r.update['state'], 'In stock');
      expect((r.update['history'] as List).single['act'], 'baseline');
      expect((r.update['history'] as List).single['date'], '2026-03-10');
    });

    test('a back-dated first event is history only', () {
      final i = Item('x', {'state': 'In stock', 'createdAt': '2026-03-10'});
      final r = appendEvents(i, [
        partEvent(id: 'a', act: 'fitted', date: '2024', car: 'p', slot: 's'),
      ]);
      expect(r.update['state'], 'In stock');
      expect((r.update['history'] as List), hasLength(2));
    });

    test('latest DATED event wins, not latest entered', () {
      final h = [
        partEvent(id: 'a', act: 'fitted', date: '2026-05-01', car: 'p'),
        partEvent(
          id: 'b',
          act: 'removed',
          date: '2026-04-01',
          car: 'p',
          state: 'Removed',
        ),
      ];
      expect(currentState(h).state!.state, 'Fitted');
    });

    test('same day keeps entry order', () {
      final h = [
        partEvent(id: 'a', act: 'fitted', date: '2026-05-01', car: 'p'),
        partEvent(
          id: 'b',
          act: 'removed',
          date: '2026-05-01',
          car: 'p',
          state: 'In stock',
        ),
      ];
      expect(currentState(h).state!.state, 'In stock');
    });

    test('month vs day in the same month: order uncertain, no change', () {
      final i = it([
        partEvent(id: 'a', act: 'fitted', date: '2026-05-14', car: 'p'),
      ], state: 'Fitted');
      final r = appendEvents(i, [
        partEvent(id: 'b', act: 'removed', date: '2026-05', state: 'Sold'),
      ]);
      expect(r.uncertain, isTrue);
      expect(r.update.containsKey('state'), isFalse);
    });

    test('year vs month: uncertain; different periods: ordered', () {
      expect(orderUncertain('2026', '2026-05'), isTrue);
      expect(orderUncertain('2025', '2026-05'), isFalse);
      expect(orderUncertain('2026-04', '2026-05-02'), isFalse);
      expect(periodStart('2026-05'), '2026-05-01');
      expect(periodStart('2026'), '2026-01-01');
    });

    test('reversal cancels an event; nothing is deleted', () {
      final h = [
        partEvent(id: 'a', act: 'fitted', date: '2026-05-01', car: 'p'),
        partEvent(id: 'r', act: 'reversed', date: '2026-05-01', corrects: 'a'),
      ];
      expect(effectiveEvents(h), isEmpty);
      expect(h, hasLength(2));
    });

    test('a spare goes back to the workshop; kept stays with the car', () {
      PartState s(String st) => stateAfter(
        PartEvent(
          partEvent(
            id: 'a',
            act: 'removed',
            date: '2026-05-01',
            car: 'p',
            slot: 's',
            state: st,
          ),
          0,
        ),
      );
      expect(s('In stock').car, '');
      expect(s('Removed').car, 'p');
      expect(s('Removed').slot, '');
    });
  });

  group('Readiness (DB-2, board doc 31/35)', () {
    WishItem w(String id, Map<String, dynamic> m) =>
        WishItem(id, {'item': id, 'status': 'Open', 'need': 'must', ...m});
    final items = {
      'a': Item('a', {'name': 'Mount', 'state': 'In stock'}),
      'b': Item('b', {'name': 'Mount', 'state': 'Ordered'}),
      'f': Item('f', {'name': 'Strut', 'state': 'Fitted'}),
    };
    Readiness r(
      WishItem x, {
      List<WishItem> others = const [],
      List<NoteEntry> notes = const [],
      Map<String, List<String>>? claims,
    }) => readinessOf(
      x,
      wishes: [x, ...others],
      notes: notes,
      items: items,
      claims:
          claims ??
          needClaims({
            'p': [x, ...others],
          }),
    );

    test('nothing recorded: Readiness not assessed', () {
      expect(r(w('x', {})).label, ReadyLabel.notAssessed);
    });
    test('no parts needed: No known blockers (proposal §2.2 rule 6)', () {
      expect(r(w('x', {'partsNone': true})).label, ReadyLabel.noBlockers);
    });
    test('need met, fit ok: Ready; fit unsure: No known blockers', () {
      final ok = w('x', {
        'needs': [
          {
            'k': 'n1',
            'name': 'Mount',
            'items': ['a'],
            'fit': 'ok',
          },
        ],
      });
      expect(r(ok).label, ReadyLabel.ready);
      final unsure = w('x', {
        'needs': [
          {
            'k': 'n1',
            'name': 'Mount',
            'items': ['a'],
            'fit': 'unsure',
          },
        ],
      });
      expect(r(unsure).label, ReadyLabel.noBlockers);
    });
    test('ordered / fitted elsewhere / not in hand: Awaiting parts', () {
      for (final ids in [
        ['b'],
        ['f'],
        <String>[],
      ]) {
        final x = w('x', {
          'needs': [
            {'k': 'n1', 'name': 'Mount', 'items': ids, 'fit': 'ok'},
          ],
        });
        expect(r(x).label, ReadyLabel.parts, reason: '$ids');
      }
    });
    test('fit "no": Awaiting parts even when in hand', () {
      final x = w('x', {
        'needs': [
          {
            'k': 'n1',
            'name': 'Mount',
            'items': ['a'],
            'fit': 'no',
          },
        ],
      });
      expect(r(x).label, ReadyLabel.parts);
    });
    test('broken link is never Ready, and listed as stale', () {
      final x = w('x', {
        'needs': [
          {
            'k': 'n1',
            'name': 'Mount',
            'items': ['gone'],
            'fit': 'ok',
          },
        ],
      });
      final res = r(x);
      expect(res.label, ReadyLabel.parts);
      expect(res.reasons.single, contains('link broken'));
      expect(res.stale, isNotEmpty);
    });
    test('cross-car allocation conflict counts for neither', () {
      final x = w('x', {
        'needs': [
          {
            'k': 'n1',
            'name': 'Mount',
            'items': ['a'],
            'fit': 'ok',
          },
        ],
      });
      final y = w('y', {
        'needs': [
          {
            'k': 'n1',
            'name': 'Mount',
            'items': ['a'],
          },
        ],
      });
      final claims = needClaims({
        'p': [x],
        'm': [y],
      });
      final res = readinessOf(
        x,
        wishes: [x],
        notes: const [],
        items: items,
        claims: claims,
      );
      expect(res.label, ReadyLabel.parts);
      expect(res.reasons.single, contains('allocation conflict'));
    });
    test('precedence: deferred > investigation > prerequisite > parts', () {
      final note = NoteEntry('n', {
        'title': 'Why no charge?',
        'status': 'Open',
      });
      final pre = w('pre', {});
      final x = w('x', {
        'whenKind': 'opportunistic',
        'waitFor': [
          {'kind': 'note', 'id': 'n'},
          {'kind': 'wish', 'id': 'pre'},
        ],
        'needs': [
          {'k': 'n1', 'name': 'Mount'},
        ],
      });
      final res = r(x, others: [pre], notes: [note]);
      expect(res.label, ReadyLabel.deferred);
      expect(res.reasons, hasLength(4));
      // A wishlist item with no due date is deferred too.
      expect(r(w('wl', {'need': 'wish'})).label, ReadyLabel.deferred);
      final y = w('y', {
        'waitFor': [
          {'kind': 'note', 'id': 'n'},
          {'kind': 'wish', 'id': 'pre'},
        ],
      });
      expect(
        r(y, others: [pre], notes: [note]).label,
        ReadyLabel.investigation,
      );
      final z = w('z', {
        'waitFor': [
          {'kind': 'wish', 'id': 'pre'},
        ],
      });
      expect(r(z, others: [pre]).label, ReadyLabel.prerequisite);
    });
    test('stale prerequisite is listed, never blocking', () {
      final dropped = w('d', {'status': 'Dropped'});
      final x = w('x', {
        'partsNone': true,
        'waitFor': [
          {'kind': 'wish', 'id': 'd'},
          {'kind': 'wish', 'id': 'deleted'},
        ],
      });
      final res = r(x, others: [dropped]);
      expect(res.label, ReadyLabel.noBlockers);
      expect(res.stale, hasLength(2));
    });
    test('sequential project: earlier milestones block later ones', () {
      final p = w('proj', {'project': true, 'sequential': true});
      final m1 = w('m1', {'parent': 'proj', 'ord': 1});
      final m2 = w('m2', {'parent': 'proj', 'ord': 2, 'partsNone': true});
      expect(r(m2, others: [p, m1]).label, ReadyLabel.prerequisite);
      final m1done = w('m1', {'parent': 'proj', 'ord': 1, 'status': 'Done'});
      expect(r(m2, others: [p, m1done]).label, ReadyLabel.noBlockers);
    });
    test('cycles: direct, indirect and through a sequential project', () {
      final a = w('a', {
        'waitFor': [
          {'kind': 'wish', 'id': 'b'},
        ],
      });
      final b = w('b', {
        'waitFor': [
          {'kind': 'wish', 'id': 'c'},
        ],
      });
      final c = w('c', {});
      final all = [a, b, c];
      expect(waitCycle('b', ['a'], all), isTrue); // b→a→b
      expect(waitCycle('c', ['a'], all), isTrue); // c→a→b→c
      expect(waitCycle('a', ['c'], all), isFalse);
      final p = w('proj', {'project': true, 'sequential': true});
      final m1 = w('m1', {'parent': 'proj', 'ord': 1});
      final m2 = w('m2', {'parent': 'proj', 'ord': 2});
      // m1 waiting for m2 closes a loop (m2 already waits for m1).
      expect(waitCycle('m1', ['m2'], [p, m1, m2]), isTrue);
      expect(waitCycle('m2', ['m1'], [p, m1, m2]), isFalse);
    });
  });

  group('Piece shares (§8 cumulative rounding)', () {
    test('last piece takes the remainder; pieces add up to the cost', () {
      final all = [
        for (var k = 0; k < 3; k++)
          Item('c$k', {
            'costCar': 'p',
            'cost': 'x',
            'unitCost': 10 / 3,
            'pb': 'EUR',
          }),
      ];
      final shares = [for (final i in all) pieceShare(i, all, 10)];
      expect(shares, [3.33, 3.33, 3.34]);
      expect(cents(shares.reduce((a, b) => a + b)), 10.0);
    });

    test('1,000 random fits, refits and edits never pass cost + 0.01', () {
      final rnd = Random(7);
      for (final whole in [10.53, 980.0, 3600.0]) {
        final n = 2 + rnd.nextInt(9);
        final all = [
          for (var k = 0; k < n; k++)
            Item('i$k', {'costCar': 'p', 'cost': 'x', 'unitCost': whole / n}),
        ];
        final carried = <String, double>{}; // piece -> share (once)
        for (var step = 0; step < 1000; step++) {
          final i = all[rnd.nextInt(n)];
          switch (rnd.nextInt(3)) {
            case 0: // fit: share only the first time
              carried.putIfAbsent(i.id, () => pieceShare(i, all, whole));
            case 1: // refit elsewhere: technical event only
              break;
            case 2: // undo of the first job releases
              carried.remove(i.id);
          }
          final total = carried.values.fold(0.0, (a, b) => a + b);
          expect(fits(whole, 0, total), isTrue);
        }
        final allIn = [for (final i in all) pieceShare(i, all, whole)];
        expect((allIn.reduce((a, b) => a + b) - whole).abs(), lessThan(0.005));
      }
    });
  });

  group('Parts in Work done (R4) and garage-cost parts', () {
    test('car sold: spare parts move to the workshop, cost stays', () async {
      final (db, st) = await garage();
      await col(db, 'inventory').doc('v8').set({
        'name': 'V8 engine',
        'state': 'In stock',
        'carId': 'm',
        'costCar': 'm',
        'cost': 'v8buy',
        'unitCost': 3000.0,
        'pb': 'USD',
        'createdAt': '2026-01-01',
      });
      await settleDown();
      await st.moveSparesToWorkshop([st.item('v8')!], '2027-05-01');
      await settleDown();
      final v8 = await item(db, 'v8');
      expect(v8.carId, '');
      expect(v8.state, 'In stock');
      expect(v8.costCar, 'm');
      expect(v8.cost, 'v8buy');
      expect(v8.history.last['tarih'] ?? v8.history.last['date'], isNotNull);
    });

    test('car sold: per part, with the car / stays / cost moves', () async {
      final (db, st) = await garage();
      await carDoc(db, 'm').collection('costs').doc('v8buy').set({
        'item': 'V8 engine and parts',
        'tutar': 3500.0,
        'pb': 'USD',
        'tarih': '2026-01-10',
        'type': 'restoration',
        'project': 'V8',
        'inv': 'parts',
      });
      for (final (id, name, u) in [
        ('v8', 'V8 engine', 3000.0),
        ('hd', 'Headers', 500.0),
        ('v6p', 'V6 water pump', null),
      ]) {
        await col(db, 'inventory').doc(id).set({
          'name': name,
          'state': 'In stock',
          'carId': 'm',
          if (u != null) ...{
            'costCar': 'm',
            'cost': 'v8buy',
            'unitCost': u,
            'pb': 'USD',
          },
          'createdAt': '2026-01-10',
        });
      }
      await settleDown();
      final car = st.car('m')!;
      await st.sellSpares(
        car,
        withCar: [st.item('hd')!],
        stay: [st.item('v6p')!],
        moveCost: [st.item('v8')!],
        date: '2027-05-01',
      );
      await settleDown();
      final hd = await item(db, 'hd');
      expect(hd.state, 'Sold');
      expect(hd.carId, 'm');
      final v6p = await item(db, 'v6p');
      expect(v6p.carId, '');
      expect(v6p.cost, '');
      final v8 = await item(db, 'v8');
      expect(v8.carId, '');
      expect(v8.costCar, garageLedger);
      expect(v8.xfer['car'], 'm');
      final g = st.gcosts.singleWhere((g) => g.fromCar == 'm');
      expect(g.tutar, 3000.0);
      expect(g.tarih, '2026-01-10');
      expect(g.kind, 'Parts');
      // The car's totals take the share off again, typed like the purchase.
      final out = movedOutOf('m', st.gcosts, st.costsOf('m'));
      expect(out.single.tutar, -3000.0);
      expect(out.single.type, CostType.restoration);
      expect(out.single.project, 'V8');
      // The purchase is still linked (not "unlinked"), and protected.
      expect(unlinkedPurchases({'m': st.costsOf('m')}, st.items), isEmpty);
      expect(
        outgoingLinks('item', '', v8.toMap()).keys,
        contains(refKey(XlKind.cost, 'm', 'v8buy')),
      );
      // A later car fitting it takes the whole share from the garage.
      final a = await st.saveJobAllocated(
        'p',
        job('V8 swap', '2027-06-01', [fit('p1', 'v8', 'strutFL')]),
      );
      expect(a.ok, isTrue, reason: a.message);
      await settleDown();
      expect(
        cents(garageUsedByCost(st.shelf, st.jobsByCar, st.gcosts)[g.id] ?? 0),
        3000.0,
      );
    });

    test('one of several parts off a position: position stays on', () async {
      final (db, st) = await garage();
      final a = await st.saveJobAllocated(
        'p',
        job('Strut parts', '2026-05-10', [
          fit('p1', 'fog1', 'strutFL'),
          fit('p2', 'fog2', 'strutFL'),
        ]),
      );
      expect(a.ok, isTrue, reason: a.message);
      await settleDown();
      final b = await st.saveJobAllocated(
        'p',
        job('One off', '2026-06-01', [
          off('q1', 'strutFL', 'spare', item: 'fog1'),
        ]),
      );
      expect(b.ok, isTrue, reason: b.message);
      await settleDown();
      final f1 = await item(db, 'fog1');
      expect(f1.state, isNot('Fitted'));
      var pos = await carDoc(db, 'p').collection('build').doc('strutFL').get();
      expect(pos.data()!['place'], 'Fitted');
      expect(pos.data()!['items'], ['fog2']);
      // The last part off: now the position goes off the car.
      final c = await st.saveJobAllocated(
        'p',
        job('Other off', '2026-07-01', [
          off('q2', 'strutFL', 'spare', item: 'fog2'),
        ]),
      );
      expect(c.ok, isTrue, reason: c.message);
      await settleDown();
      pos = await carDoc(db, 'p').collection('build').doc('strutFL').get();
      expect(pos.data()!['place'], 'Off the car');
    });

    test('fittedOn: the day a part last went on', () async {
      final (_, st) = await garage();
      expect(fittedOn(st.item('fog1')!), '');
      final a = await st.saveJobAllocated(
        'p',
        job('Fog lights to LED', '2026-05-10', [fit('p1', 'fog1', 'fogL')]),
      );
      expect(a.ok, isTrue, reason: a.message);
      await settleDown();
      expect(fittedOn(st.item('fog1')!), '2026-05-10');
    });

    test('Taken off lists parts by name, position underneath', () async {
      final (_, st) = await garage();
      final a = await st.saveJobAllocated(
        'p',
        job('Fog lights to LED', '2026-05-10', [
          fit('p1', 'fog1', 'fogL'),
          fit('p2', 'fog2', 'fogR'),
        ]),
      );
      expect(a.ok, isTrue, reason: a.message);
      await settleDown();
      final c = takeOffChoices(st, st.car('p')!);
      final parts = [
        for (final o in c)
          if (o.item != null) '${o.item!.name} @ ${o.pos?.name}',
      ];
      expect(parts, [
        'LED fog light @ Fog light left',
        'LED fog light @ Fog light right',
      ]);
      // Positions with no recorded part come after, by position name.
      expect(c.where((o) => o.item == null).map((o) => o.pos!.name), [
        'Door trim',
        'Front left dust cover',
        'Front left strut',
        'Front left strut mount',
      ]);
      // A part fitted on the Work done being edited is never offered.
      final ex = takeOffChoices(st, st.car('p')!, exclude: {'fog1'});
      expect(ex.where((o) => o.item?.id == 'fog1'), isEmpty);
      expect(ex.any((o) => o.item == null && o.pos!.id == 'fogL'), isTrue);
    });

    test('S3 fog lights: fit (share), remove, refit: shares once', () async {
      final (db, st) = await garage();
      final a = await st.saveJobAllocated(
        'p',
        job('Fog lights to LED', '2026-05-10', [
          fit('p1', 'fog1', 'fogL'),
          fit('p2', 'fog2', 'fogR'),
        ]),
      );
      expect(a.ok, isTrue, reason: a.message);
      await settleDown();
      var j = await jobData(db, 'p', a.id);
      expect(cents(sharesOf(j, 'fogs')), 100.01);
      var f1 = await item(db, 'fog1');
      expect(f1.state, 'Fitted');
      expect(f1.slot, 'fogL');
      expect(f1.alloc, a.id);
      final b1 = await carDoc(db, 'p').collection('build').doc('fogL').get();
      expect(b1.data()!['items'], ['fog1']);
      // Removed as spare, then refitted in another job: no new share.
      final b = await st.saveJobAllocated(
        'p',
        job('Fog light off for bumper', '2026-06-01', [
          off('p1', 'fogL', 'spare', item: 'fog1'),
        ]),
      );
      expect(b.ok, isTrue, reason: b.message);
      await settleDown();
      f1 = await item(db, 'fog1');
      expect(f1.state, 'In stock');
      expect(f1.carId, '');
      final c = await st.saveJobAllocated(
        'p',
        job('Bumper back on', '2026-06-20', [fit('p1', 'fog1', 'fogL')]),
      );
      expect(c.ok, isTrue, reason: c.message);
      await settleDown();
      final jc = await jobData(db, 'p', c.id);
      expect(sharesOf(jc, 'fogs'), 0);
      f1 = await item(db, 'fog1');
      expect(f1.state, 'Fitted');
      expect(f1.alloc, a.id);
      // Undo (delete) of the refit job leaves the first share.
      expect((await st.deleteJobChecked('p', c.id)).ok, isTrue);
      await settleDown();
      f1 = await item(db, 'fog1');
      expect(f1.state, 'In stock');
      expect(f1.alloc, a.id);
      // Undo of the first job releases its share.
      expect((await st.deleteJobChecked('p', b.id)).ok, isTrue);
      await settleDown();
      expect((await st.deleteJobChecked('p', a.id)).ok, isTrue);
      await settleDown();
      f1 = await item(db, 'fog1');
      expect(f1.alloc, '');
      expect(f1.state, 'In stock'); // baseline again
      expect(f1.history.length, greaterThan(4)); // nothing deleted
      j = (await carDoc(db, 'p').collection('jobs').get()).docs.isEmpty
          ? {}
          : j;
      expect(j, isEmpty);
    });

    test('S4 clips: 1 of 10 garage clips moves 1 to the car', () async {
      final (db, st) = await garage();
      final a = await st.saveJobAllocated(
        'p',
        job('AOS change', '2026-07-01', [fit('p1', 'clip0', 'trim')]),
      );
      expect(a.ok, isTrue, reason: a.message);
      await settleDown();
      final j = await jobData(db, 'p', a.id);
      expect(sharesOf(j, garageCostId('clips')), 1.0);
      final g = (await col(db, 'gcosts').doc('clips').get()).data()!;
      expect(g['alloc'], contains('p/${a.id}'));
      expect(g['allocRev'], 1);
      // Car totals get 1 at the garage cost's date; garage keeps 9.
      final jobs = st.jobsByCar;
      expect(jobSharesByGarageCost(jobs, st.gcosts)['clips'], 1.0);
      final asCost = garageJobCostsOf('p', st.jobsOf('p'), st.gcosts).single;
      expect(asCost.tutar, 1.0);
      expect(asCost.tarih, '2026-04-01');
      expect(asCost.pb, 'USD');
      expect(garageLeft(st.gcosts.single, st.shelf, st.jobsByCar), 9.0);
    });

    test('garage cost: shelf charges and job shares share one limit', () async {
      final (db, st) = await garage();
      // A shelf charge made before Stage 3 (no alloc on the gcost).
      await col(db, 'shelf').doc('box').set({
        'name': 'Clip box',
        'costCar': garageLedger,
        'cost': 'clips',
        'uses': [
          {'id': 'u1', 'tarih': '2026-05-01', 'car': 'm', 'charge': 9.5},
        ],
      });
      await settleDown();
      final a = await st.saveJobAllocated(
        'p',
        job('Door trim', '2026-07-01', [fit('p1', 'clip0', 'trim')]),
      );
      expect(a.ok, isFalse);
      expect(a.message, contains('left to share'));
      // A smaller charge leaves room.
      await col(db, 'shelf').doc('box').update({
        'uses': [
          {'id': 'u1', 'tarih': '2026-05-01', 'car': 'm', 'charge': 9.0},
        ],
      });
      await settleDown();
      final b = await st.saveJobAllocated(
        'p',
        job('Door trim', '2026-07-01', [fit('p1', 'clip0', 'trim')]),
      );
      expect(b.ok, isTrue, reason: b.message);
      await settleDown();
      final g = (await col(db, 'gcosts').doc('clips').get()).data()!;
      expect(g['alloc'], containsAll(['shelf:box', 'p/${b.id}']));
      // Now the shelf cannot charge more.
      final c = await st.saveShelfUse('box', {
        'tarih': '2026-07-02',
        'car': 'm',
        'charge': 0.5,
      });
      expect(c.ok, isFalse);
    });

    test('S6 a piece fitted on one car cannot be fitted on another', () async {
      final (db, st) = await garage();
      final a = await st.saveJobAllocated(
        'p',
        job('Trim', '2026-07-01', [fit('p1', 'clip1', 'trim')]),
      );
      expect(a.ok, isTrue);
      await settleDown();
      final b = await st.saveJobAllocated(
        'm',
        job('Trim', '2026-07-05', [fit('p1', 'clip1', 'mtrim')]),
      );
      expect(b.ok, isFalse);
      expect(b.message, contains('on another car'));
      // Back-dated before its latest event: history only, allowed.
      final c = await st.saveJobAllocated(
        'm',
        job('Old record', '2025-01-01', [fit('p1', 'clip1', 'mtrim')]),
      );
      expect(c.ok, isTrue, reason: c.message);
      await settleDown();
      final i = await item(db, 'clip1');
      expect(i.carId, 'p'); // state from the latest dated event
      expect(i.history.where((h) => h['act'] == 'fitted'), hasLength(2));
    });

    test('a car-ledger piece fitted to another car keeps its money', () async {
      final (db, st) = await garage();
      final a = await st.saveJobAllocated(
        'm',
        job('Fog on Mustang', '2026-07-01', [fit('p1', 'fog1', 'mtrim')]),
      );
      expect(a.ok, isTrue, reason: a.message);
      await settleDown();
      final j = await jobData(db, 'm', a.id);
      expect((j['lines'] as List), isEmpty);
      expect((await item(db, 'fog1')).alloc, '');
    });

    test('S2 struts: removed parts by fate; thrown away = no item', () async {
      final (db, st) = await garage();
      final before = (await col(db, 'inventory').get()).docs.length;
      final a = await st.saveJobAllocated(
        'p',
        job('Front strut replacement', '2026-09-01', [
          off('p1', 'mountFL', 'spare'),
          off('p2', 'dustFL', 'discarded'),
          off('p3', 'strutFL', 'kept'),
        ]),
      );
      expect(a.ok, isTrue, reason: a.message);
      await settleDown();
      final inv = await col(db, 'inventory').get();
      expect(inv.docs.length, before + 2);
      final mount = inv.docs
          .map((d) => Item(d.id, d.data()))
          .firstWhere((i) => i.name == 'Front left strut mount');
      expect(mount.state, 'In stock');
      expect(mount.cost, '');
      expect(mount.unitCost, isNull);
      expect(mount.partNo, '997.343.511');
      expect(mount.src, 'removed');
      final strut = inv.docs
          .map((d) => Item(d.id, d.data()))
          .firstWhere((i) => i.name == 'Front left strut');
      expect(strut.state, 'Removed');
      expect(strut.carId, 'p');
      final dust = (await carDoc(
        db,
        'p',
      ).collection('build').doc('dustFL').get()).data()!;
      expect(dust['place'], 'Off the car');
      expect(dust['fate'], 'Gone');
      expect(dust['removedOn'], '2026-09-01');
      final j = await jobData(db, 'p', a.id);
      final parts = partsOf(j);
      expect(parts.firstWhere((p) => p.e == 'p1').item, mount.id);
      // Re-saving with the editor's copy (no item id yet) makes no second
      // record; taking the dust cover line out restores its record.
      final b = await st.saveJobAllocated(
        'p',
        job('Front strut replacement', '2026-09-01', [
          off('p1', 'mountFL', 'spare'),
          off('p3', 'strutFL', 'kept'),
        ]),
        id: a.id,
      );
      expect(b.ok, isTrue, reason: b.message);
      await settleDown();
      expect((await col(db, 'inventory').get()).docs.length, before + 2);
      final dust2 = (await carDoc(
        db,
        'p',
      ).collection('build').doc('dustFL').get()).data()!;
      expect(dust2['place'], 'Fitted');
      expect(dust2.containsKey('fate'), isFalse);
    });

    test('a part not on the build sheet, taken off by name', () async {
      final (db, st) = await garage();
      final a = await st.saveJobAllocated(
        'p',
        job('Front strut replacement', '2026-09-01', [
          {'e': 'p1', 'act': 'removed', 'fate': 'spare', 'note': 'Strut mount'},
          {
            'e': 'p2',
            'act': 'removed',
            'fate': 'discarded',
            'note': 'Dust cover',
          },
        ]),
      );
      expect(a.ok, isTrue, reason: a.message);
      await settleDown();
      final made = (await col(db, 'inventory').get()).docs
          .map((d) => Item(d.id, d.data()))
          .where((i) => i.src == 'removed')
          .toList();
      expect(made.single.name, 'Strut mount');
      expect(made.single.state, 'In stock');
      expect(made.single.cost, '');
      final parts = partsOf(await jobData(db, 'p', a.id));
      expect(parts.first.item, made.single.id);
      expect(parts.last.item, '');
      expect(parts.last.note, 'Dust cover');
    });

    test('a new part fitted by name: one record, no price', () async {
      final (db, st) = await garage();
      final a = await st.saveJobAllocated(
        'p',
        job('Door trim', '2026-09-01', [
          {'e': 'p1', 'act': 'fitted', 'slot': 'trim', 'note': 'Trim seal'},
        ]),
      );
      expect(a.ok, isTrue, reason: a.message);
      await settleDown();
      Future<List<Item>> made() async => (await col(db, 'inventory').get()).docs
          .map((d) => Item(d.id, d.data()))
          .where((i) => i.src == 'fitted')
          .toList();
      final i = (await made()).single;
      expect(i.name, 'Trim seal');
      expect(i.state, 'Fitted');
      expect(i.slot, 'trim');
      expect(i.cost, '');
      expect((await jobData(db, 'p', a.id))['lines'], isEmpty);
      // The editor's copy (no id yet) saved again makes no second record.
      final b = await st.saveJobAllocated(
        'p',
        job('Door trim', '2026-09-01', [
          {'e': 'p1', 'act': 'fitted', 'slot': 'trim', 'note': 'Trim seal'},
        ]),
        id: a.id,
      );
      expect(b.ok, isTrue, reason: b.message);
      await settleDown();
      expect(await made(), hasLength(1));
    });

    test('S5 purchase already linked whole by hand: no second share', () async {
      final (db, st) = await garage();
      // Before Stage 3: the whole fog purchase linked to a Work done.
      final a = await st.saveJobAllocated('p', {
        'tarih': '2026-05-05',
        'title': 'Fog lights bought',
        'lines': [
          {
            'item': 'Fog lights',
            'costIds': ['fogs'],
          },
        ],
      });
      expect(a.ok, isTrue, reason: a.message);
      await settleDown();
      final b = await st.saveJobAllocated(
        'p',
        job('Fog lights fitted', '2026-05-10', [fit('p1', 'fog1', 'fogL')]),
      );
      expect(b.ok, isTrue, reason: b.message);
      await settleDown();
      expect((await jobData(db, 'p', b.id))['lines'], isEmpty);
      final f = await item(db, 'fog1');
      expect(f.state, 'Fitted');
      expect(f.alloc, '');
    });

    test('existing item thrown away: kept as Scrapped (doc 35)', () async {
      final (db, st) = await garage();
      final a = await st.saveJobAllocated(
        'p',
        job('Fog on', '2026-05-10', [fit('p1', 'fog1', 'fogL')]),
      );
      expect(a.ok, isTrue);
      await settleDown();
      final b = await st.saveJobAllocated(
        'p',
        job('Fog broke', '2026-08-10', [
          off('p1', 'fogL', 'discarded', item: 'fog1'),
        ]),
      );
      expect(b.ok, isTrue, reason: b.message);
      await settleDown();
      final f = await item(db, 'fog1');
      expect(f.state, 'Scrapped');
      expect(f.alloc, a.id); // its purchase stays where it was
      final fogL = (await carDoc(
        db,
        'p',
      ).collection('build').doc('fogL').get()).data()!;
      expect(fogL['items'], isEmpty);
    });

    test('job edits: slot change = reversal + new event; replay', () async {
      final (db, st) = await garage();
      final a = await st.saveJobAllocated(
        'p',
        job('Trim', '2026-07-01', [
          fit('p1', 'clip0', 'trim'),
          fit('p2', 'clip1', 'trim'),
        ]),
      );
      expect(a.ok, isTrue);
      await settleDown();
      expect(sharesOf(await jobData(db, 'p', a.id), garageCostId('clips')), 2);
      // Count 2 -> 1, and the remaining piece moves position.
      final b = await st.saveJobAllocated(
        'p',
        job('Trim', '2026-07-01', [fit('p1', 'clip0', 'fogL')]),
        id: a.id,
      );
      expect(b.ok, isTrue, reason: b.message);
      await settleDown();
      expect(sharesOf(await jobData(db, 'p', a.id), garageCostId('clips')), 1);
      final c0 = await item(db, 'clip0');
      final c1 = await item(db, 'clip1');
      expect(c0.slot, 'fogL');
      expect(c1.state, 'In stock');
      expect(c1.alloc, '');
      expect(c1.history.where((h) => h['act'] == 'reversed'), hasLength(1));
      final trim = (await carDoc(
        db,
        'p',
      ).collection('build').doc('trim').get()).data()!;
      expect(trim['items'], isEmpty);
      // Delete: replays to never-edited.
      expect((await st.deleteJobChecked('p', a.id)).ok, isTrue);
      await settleDown();
      final z = await item(db, 'clip0');
      expect(z.state, 'In stock');
      expect(z.slot, '');
      expect(z.alloc, '');
      final g = (await col(db, 'gcosts').doc('clips').get()).data()!;
      expect(g['allocRev'], 2);
    });

    test('a Work done with title and date only still saves', () async {
      final (_, st) = await garage();
      final a = await st.saveJobAllocated('p', job('Wash', '2026-07-01', []));
      expect(a.ok, isTrue);
    });
  });

  group('Links, strict delete, carry-over (§3)', () {
    test('needs, waitFor, parts and garage lines are link targets', () {
      final w = outgoingLinks('wish', 'p', {
        'needs': [
          {
            'k': 'n1',
            'name': 'Mount',
            'items': ['i1'],
            'shelf': 's1',
          },
        ],
        'waitFor': [
          {'kind': 'note', 'id': 'n9'},
          {'kind': 'wish', 'id': 'w2'},
        ],
      }).keys;
      expect(
        w,
        containsAll([
          itemKey('i1'),
          shelfKey('s1'),
          noteKey('p', 'n9'),
          wishKey('p', 'w2'),
        ]),
      );
      final j = outgoingLinks('job', 'p', {
        'lines': [
          {
            'item': 'clip',
            'costIds': [garageCostId('g1')],
          },
        ],
        'parts': [
          {'e': 'p1', 'act': 'fitted', 'item': 'i1'},
        ],
      }).keys;
      expect(j, containsAll([gcostKey('g1'), itemKey('i1')]));
      expect(j.any((k) => k.startsWith('cost:')), isFalse);
      final i = outgoingLinks('item', '', {
        'costCar': garageLedger,
        'cost': 'g1',
      }).keys;
      expect(i, [gcostKey('g1')]);
    });

    test('a need on a missing part is refused (strict link)', () async {
      final (_, st) = await garage();
      final r = await st.saveWishChecked('p', {
        'item': 'Struts',
        'status': 'Open',
        'needs': [
          {
            'k': 'n1',
            'name': 'Mount',
            'items': ['nope'],
          },
        ],
      });
      expect(r.ok, isFalse);
      expect(r.message, contains('the part no longer exists'));
      final ok = await st.saveWishChecked('p', {
        'item': 'Struts',
        'status': 'Open',
        'needs': [
          {
            'k': 'n1',
            'name': 'Clip',
            'items': ['clip3'],
          },
        ],
      });
      expect(ok.ok, isTrue, reason: ok.message);
    });

    test('single part delete goes through the strict link check', () async {
      final (db, st) = await garage();
      await st.saveWishChecked('p', {
        'item': 'Trim',
        'status': 'Open',
        'needs': [
          {
            'k': 'n1',
            'name': 'Clip',
            'items': ['clip3'],
          },
        ],
      });
      await settleDown();
      final kept = await st.deleteItemChecked(st.item('clip3')!);
      expect(kept.join(), contains('part needed'));
      expect((await col(db, 'inventory').doc('clip3').get()).exists, isTrue);
      final a = await st.saveJobAllocated(
        'p',
        job('Trim', '2026-07-01', [fit('p1', 'clip4', 'trim')]),
      );
      expect(a.ok, isTrue);
      await settleDown();
      final kept2 = await st.deleteItemChecked(st.item('clip4')!);
      expect(kept2, isNotEmpty);
      final gone = await st.deleteItemChecked(st.item('clip5')!);
      expect(gone, isEmpty);
      expect((await col(db, 'inventory').doc('clip5').get()).exists, isFalse);
    });

    test('editor saves keep needs, waitFor, parts and history', () {
      final old = {
        'item': 'x',
        'needs': [
          {'k': 'n1', 'name': 'a'},
        ],
        'waitFor': [
          {'kind': 'wish', 'id': 'w'},
        ],
        'sequential': true,
        'partsNone': true,
      };
      final kept = carryOver(old, {'item': 'y'});
      for (final f in ['needs', 'waitFor', 'sequential', 'partsNone']) {
        expect(kept[f], old[f], reason: f);
      }
      final i = Item('i', {
        'name': 'Clip',
        'history': [partEvent(id: 'a', act: 'fitted', date: '2026-05-01')],
        'alloc': 'job1',
      });
      final back = Item('i', i.toMap());
      expect(back.history, hasLength(1));
      expect(back.alloc, 'job1');
      final jp = JobPart({'e': 'p1', 'act': 'removed', 'fate': 'sold'});
      expect(JobPart(jp.toMap()).sameAs(jp), isTrue);
    });

    test('integrity: garage parts and lines are not broken links', () async {
      final (_, st) = await garage();
      final a = await st.saveJobAllocated(
        'p',
        job('Trim', '2026-07-01', [fit('p1', 'clip0', 'trim')]),
      );
      expect(a.ok, isTrue);
      await settleDown();
      expect(brokenLinks(st), isEmpty);
    });
  });

  testWidgets('live cross-car conflict shows on the next frame', (t) async {
    t.view.physicalSize = const Size(1236, 2700);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    late FakeFirebaseFirestore db;
    late Store st;
    await t.runAsync(() async {
      (db, st) = await garage();
      await carDoc(db, 'm').collection('wish').doc('mw').set({
        'item': 'Mustang trim',
        'status': 'Open',
        'need': 'must',
        'needs': [
          {
            'k': 'n1',
            'name': 'Clip',
            'items': ['clip7'],
            'fit': 'ok',
          },
        ],
      });
      await settleDown();
    });
    await t.pumpWidget(
      MaterialApp(
        home: StoreScope(
          store: st,
          child: Scaffold(
            body: Builder(
              builder: (c) {
                final s = StoreScope.of(c);
                final w = s.wishOf('m').firstOrNull;
                return w == null
                    ? const SizedBox()
                    : readinessLine(s, 'm', w) ?? const Text('none');
              },
            ),
          ),
        ),
      ),
    );
    await t.pump();
    expect(find.text('Ready'), findsOneWidget);
    await t.runAsync(() async {
      await carDoc(db, 'p').collection('wish').doc('pw').set({
        'item': 'Porsche trim',
        'status': 'Open',
        'need': 'must',
        'needs': [
          {
            'k': 'n1',
            'name': 'Clip',
            'items': ['clip7'],
          },
        ],
      });
      await settleDown();
    });
    await t.pump();
    expect(find.textContaining('allocation conflict'), findsOneWidget);
  });

  testWidgets('work item editor: readiness, parts needed, waits for', (
    t,
  ) async {
    t.view.physicalSize = const Size(1236, 2700);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    late Store st;
    await t.runAsync(() async {
      final (_, s) = await garage();
      st = s;
    });
    await t.pumpWidget(
      MaterialApp(
        home: StoreScope(
          store: st,
          child: WishEditor(car: st.car('p')!),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Readiness: Deferred'), findsOneWidget);
    expect(find.text('No parts needed'), findsOneWidget);
    await t.scrollUntilVisible(
      find.text('WAITS FOR'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('WAITS FOR'), findsOneWidget);
  });

  testWidgets('Work done editor lists parts; part page shows history', (
    t,
  ) async {
    t.view.physicalSize = const Size(1236, 2700);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    late Store st;
    await t.runAsync(() async {
      final (_, s) = await garage();
      st = s;
      await st.saveJobAllocated(
        'p',
        job('Door trim', '2026-07-01', [
          fit('p1', 'clip0', 'trim'),
          off('p2', 'dustFL', 'discarded'),
        ]),
      );
      await settleDown();
    });
    final j = st.jobsOf('p').single;
    await t.pumpWidget(
      MaterialApp(
        home: StoreScope(
          store: st,
          child: JobEditor(car: st.car('p')!, job: j),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('Taken off: Front left dust cover'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Trim clip'), findsOneWidget);
    expect(find.textContaining('Fitted · Door trim'), findsOneWidget);
    expect(find.text('Taken off: Front left dust cover'), findsOneWidget);
    expect(find.text('\$1'), findsOneWidget, reason: 'its garage share');
    await t.pumpWidget(
      MaterialApp(
        home: StoreScope(
          store: st,
          child: ItemPage(item: st.item('clip0')),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('Recorded as In stock'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('HISTORY'), findsOneWidget);
    // The part page grew (Merge / Split buttons): scroll to the last line.
    await t.scrollUntilVisible(
      find.text('Fitted · 997 · Door trim'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Fitted · 997 · Door trim'), findsOneWidget);
    expect(find.text('Recorded as In stock'), findsOneWidget);
  });
}
