// Stage 2 (owner go 2026-12-08 09:13Z): DB-1 necessity, DB-3 timing, the
// privacy filter, and R3 expenses in Work done (hand links, shares, the
// cost document as conflict point, "Record as a cost", purchases used by
// a job count as sorted). Board docs 30–34.
import 'dart:math';

import 'package:carprojects/allocation.dart';
import 'package:carprojects/dashboard.dart';
import 'package:carprojects/edit.dart';
import 'package:carprojects/inventory.dart';
import 'package:carprojects/knowledge_export.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/packages.dart';
import 'package:carprojects/privacy.dart';
import 'package:carprojects/progress.dart';
import 'package:carprojects/screens/jobs.dart' show jobTotal;
import 'package:carprojects/screens/search.dart';
import 'package:carprojects/store.dart';
import 'package:carprojects/timing.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_money/garage_money.dart';

const uid = 'u';

Future<void> settleDown() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

DocumentReference<Map<String, dynamic>> carDoc(
  FakeFirebaseFirestore db,
  String c,
) => db.collection('users').doc(uid).collection('garage').doc(c);

/// The Porsche front strut job of 1 September 2026 (owner, 07:57Z):
/// purchases in three currencies on different dates.
Future<(FakeFirebaseFirestore, Store)> struts() async {
  final db = FakeFirebaseFirestore();
  await carDoc(db, 'p').set({'name': '997', 'currency': 'EUR', 'ord': 1});
  final costs = carDoc(db, 'p').collection('costs');
  await costs.doc('bil').set({
    'item': 'Bilstein B4 DampTronic struts',
    'tutar': 980.0,
    'pb': 'USD',
    'tarih': '2026-06-12',
  });
  await costs.doc('mnt').set({
    'item': 'Strut mount kits',
    'tutar': 240.0,
    'pb': 'EUR',
    'tarih': '2026-07-03',
  });
  await costs.doc('lnk').set({
    'item': 'Sway bar links',
    'tutar': 3600.0,
    'pb': 'TL',
    'tarih': '2026-08-20',
  });
  await costs.doc('bolts').set({
    'item': 'Bolts and nuts (two jobs)',
    'tutar': 100.0,
    'pb': 'EUR',
    'tarih': '2026-08-21',
  });
  final st = Store(uid, db: db)
    ..syncWait = const Duration(milliseconds: 300)
    ..serverGet = (q) => q.get();
  st.start();
  await settleDown();
  return (db, st);
}

Map<String, dynamic> strutJob(List<Map<String, dynamic>> lines) => {
  'tarih': '2026-09-01',
  'title': 'Front strut replacement',
  'type': 'maintenance',
  'lines': lines,
};

void main() {
  group('DB-1 necessity', () {
    test('read from must when not stored; stored need wins', () {
      expect(WishItem('a', {'must': true}).need, 'must');
      expect(WishItem('b', {}).need, 'wish');
      expect(WishItem('c', {'need': 'better', 'must': false}).need, 'better');
      expect(WishItem('d', {'need': 'nonsense', 'must': true}).need, 'must');
    });

    test('combine keeps the stronger need, and must in step', () {
      expect(strongerNeed('wish', 'better'), 'better');
      expect(strongerNeed('must', 'better'), 'must');
      final keep = WishItem('k', {'title': 'A', 'need': 'better'});
      final drop = WishItem('d', {'title': 'B', 'need': 'wish'});
      final (k, _) = combineData(keep, drop, title: 'A', today: '2026-12-08');
      expect(k['need'], 'better');
      expect(k['must'], false);
    });

    test('editors that do not show the new fields keep them', () {
      final old = {
        'need': 'better',
        'when': 'before spring',
        'whenKind': 'season',
        'due': '2027-03',
        'visit': true,
        'alloc': ['j1'],
        'allocRev': 3,
      };
      final out = carryOver(old, {'title': 'x'});
      for (final k in old.keys) {
        expect(out[k], old[k], reason: k);
      }
    });

    test('outstanding text and dashboard separate the three levels', () {
      final w = [
        WishItem('1', {'title': 'AOS', 'need': 'must', 'must': true}),
        WishItem('2', {'title': 'Lip', 'need': 'better'}),
        WishItem('3', {'title': 'Wing'}),
      ];
      expect(
        outstandingText(w),
        '1 must do · 1 better to do · 1 on the wishlist',
      );
      final d = dashboardFor(
        car: Car('p', {'name': '997'}),
        wishes: w,
        notes: const [],
        maint: const [],
        jobs: const [],
        docs: const [],
        photos: const [],
        costs: const [],
        budgets: const [],
        items: const [],
        today: DateTime(2026, 12, 8),
      );
      expect(
        [for (final b in d.blocks) b.kind],
        [BlockKind.mustDo, BlockKind.better, BlockKind.wishlist],
      );
    });
  });

  group('DB-3 timing', () {
    test('a month or year is due at the end of that period', () {
      expect(dueEnd('2027-03'), DateTime(2027, 3, 31));
      expect(dueEnd('2027'), DateTime(2027, 12, 31));
      expect(dueEnd('2027-03-15'), DateTime(2027, 3, 15));
      expect(dueEnd(''), isNull);
    });

    test('year-only is never a precise deadline; opportunistic never due', () {
      final y = WishItem('y', {'title': 'Paint', 'due': '2026'});
      expect(wishOverdue(y, DateTime(2026, 12, 31)), isFalse);
      expect(wishOverdue(y, DateTime(2027, 1, 1)), isTrue);
      final o = WishItem('o', {
        'title': 'Hardtop',
        'due': '2020',
        'whenKind': 'opportunistic',
      });
      expect(wishOverdue(o, DateTime(2026, 12, 8)), isFalse);
      final done = WishItem('d', {
        'title': 'X',
        'due': '2020',
        'status': 'Done',
      });
      expect(wishOverdue(done, DateTime(2026, 12, 8)), isFalse);
    });

    test('an old date left on opportunistic work is not shown', () {
      final o = WishItem('o', {
        'title': 'Hardtop',
        'due': '2020',
        'whenKind': 'opportunistic',
      });
      expect(whenLine(o), 'When the chance comes');
    });

    test('overdue planned work goes to Needs attention', () {
      final d = dashboardFor(
        car: Car('p', {'name': '997'}),
        wishes: [
          WishItem('1', {
            'title': 'Brake fluid',
            'need': 'must',
            'must': true,
            'due': '2026-11',
          }),
        ],
        notes: const [],
        maint: const [],
        jobs: const [],
        docs: const [],
        photos: const [],
        costs: const [],
        budgets: const [],
        items: const [],
        today: DateTime(2026, 12, 8),
      );
      expect(d.blocks.first.kind, BlockKind.attention);
      expect(d.blocks.first.lines.single.sub, 'Planned by November 2026');
    });
  });

  group('privacy filter (lib/privacy.dart)', () {
    test('money fields go, links to costs stay as ids', () {
      final car = withoutPrivate('car', {
        'name': '997',
        'faiz': 0.35,
        'margin': 0.2,
        'saleTutar': 1,
      });
      expect(car.keys, ['name']);
      final job = withoutPrivate('jobs', {
        'title': 'Struts',
        'lines': [
          {
            'item': 'Struts',
            'tutar': 9,
            'pb': 'EUR',
            'costIds': ['c'],
            'shares': {'c': 4},
          },
        ],
      });
      expect((job['lines'] as List).single, {
        'item': 'Struts',
        'costIds': ['c'],
      });
    });

    test('export leaves out finances by default and says so', () {
      const recs = [
        ExportRecord('costs', 'c', {'item': 'x', 'tutar': 1}),
        ExportRecord('budget', 'b', {'item': 'y'}),
        ExportRecord('inventory', 'i', {'name': 'Fuse', 'unitCost': 5}),
        ExportRecord('wish', 'w', {'title': 'AOS'}),
      ];
      final out = exportable(recs, finances: false);
      expect([for (final r in out) r.col], ['inventory', 'wish']);
      expect(out.first.data.containsKey('unitCost'), isFalse);
      expect(exportable(recs, finances: true).length, 4);
    });

    test('search hides costs unless asked', () async {
      final (_, st) = await struts();
      expect(searchGarage(st, 'Bilstein'), isEmpty);
      expect(searchGarage(st, 'Bilstein', finances: true), isNotEmpty);
      // The Costs type alone does not open the lock (owner UAT V-28).
      expect(searchGarage(st, 'Bilstein', kind: 'Costs'), isEmpty);
      expect(
        searchGarage(st, 'Bilstein', kind: 'Costs', finances: true),
        isNotEmpty,
      );
    });
  });

  group('R3 allocation rules', () {
    test('a share is taken; a link without one takes the whole cost', () {
      final data = strutJob([
        {
          'item': 'Bolts',
          'costIds': ['bolts'],
          'shares': {'bolts': 40.0},
        },
        {
          'item': 'Mounts',
          'costIds': ['mnt'],
        },
      ]);
      expect(jobShare(data, 'bolts', 100), 40);
      expect(jobShare(data, 'mnt', 240), 240);
      expect(jobShare(data, 'other', 5), 0);
    });

    test('tolerance is one cent on the total and never accumulates', () {
      final r = Random(7);
      const whole = 123.45;
      final taken = <double>[];
      for (var i = 0; i < 1000; i++) {
        final others = taken.fold(0.0, (a, b) => a + b);
        final want = cents(r.nextDouble() * 30);
        if (fits(whole, others, want)) taken.add(cents(want));
        if (taken.isNotEmpty && r.nextBool()) {
          taken.removeAt(r.nextInt(taken.length)); // an edit or unlink
        }
        final sum = taken.fold(0.0, (a, b) => a + b);
        expect(sum, lessThanOrEqualTo(whole + allocTolerance + 1e-9));
      }
    });

    test('the job total takes each share at its cost date', () {
      const rates = [Rate('2025-01-02', 40, 42)];
      final m = Money(rates.toList(), today: '2025-12-31');
      final c = Cost('c1', {
        'item': 'Pump',
        'tutar': 420.0,
        'pb': 'TL',
        'tarih': '2025-01-02',
      });
      Job job(Map<String, dynamic>? shares) => Job('j', {
        'tarih': '2025-06-01',
        'lines': [
          {
            'item': 'Pump',
            'costIds': ['c1'],
            'shares': ?shares,
          },
        ],
      });
      final car = Car('p', {'currency': 'EUR'});
      expect(jobTotal(job(null), car, [c], m), closeTo(10, 1e-9));
      expect(jobTotal(job({'c1': 105.0}), car, [c], m), closeTo(2.5, 1e-9));
    });

    test('a cost shared out beyond its amount is reported', () {
      final c = Cost('c', {'item': 'x', 'tutar': 100.0, 'pb': 'EUR'});
      Job j(String id, double s) => Job(id, {
        'lines': [
          {
            'item': 'x',
            'costIds': ['c'],
            'shares': {'c': s},
          },
        ],
      });
      expect(overAllocated([j('a', 60), j('b', 40)], [c]), isEmpty);
      expect(overAllocated([j('a', 60), j('b', 41)], [c]), {'c': 101});
    });

    test('a purchase used by a Work done record is sorted', () {
      final c = Cost('c', {'item': 'Alignment', 'tutar': 50.0});
      final j = Job('j', {
        'lines': [
          {
            'item': 'Alignment',
            'costIds': ['c'],
          },
        ],
      });
      expect(
        unlinkedPurchases({
          'p': [c],
        }, const []),
        hasLength(1),
      );
      expect(
        unlinkedPurchases(
          {
            'p': [c],
          },
          const [],
          jobsByCar: {
            'p': [j],
          },
        ),
        isEmpty,
      );
    });
  });

  group('R3 on the database (struts scenario)', () {
    test('one job links purchases in three currencies; costs untouched '
        'except alloc and allocRev', () async {
      final (db, st) = await struts();
      final before = (await carDoc(
        db,
        'p',
      ).collection('costs').doc('bil').get()).data()!;
      final r = await st.saveJobAllocated(
        'p',
        strutJob([
          {
            'item': 'Bilstein B4 DampTronic struts',
            'costIds': ['bil'],
          },
          {
            'item': 'Strut mount kits',
            'costIds': ['mnt'],
          },
          {
            'item': 'Sway bar links',
            'costIds': ['lnk'],
          },
          {'item': 'Wheel alignment', 'tutar': 1500.0, 'pb': 'TL'},
          {'item': 'Installation labour'},
        ]),
      );
      expect(r.ok, isTrue, reason: r.message);
      final after = (await carDoc(
        db,
        'p',
      ).collection('costs').doc('bil').get()).data()!;
      for (final k in ['item', 'tutar', 'pb', 'tarih']) {
        expect(after[k], before[k], reason: k);
      }
      expect(after['alloc'], [r.id]);
      expect(after['allocRev'], 1);
      final job = (await carDoc(
        db,
        'p',
      ).collection('jobs').doc(r.id).get()).data()!;
      expect(job['tarih'], '2026-09-01');
      expect((job['lines'] as List).length, 5);
    });

    test('shares across two jobs; over-allocation refused, nothing '
        'written', () async {
      final (db, st) = await struts();
      final a = await st.saveJobAllocated(
        'p',
        strutJob([
          {
            'item': 'Bolts',
            'costIds': ['bolts'],
            'shares': {'bolts': 60.0},
          },
        ]),
      );
      expect(a.ok, isTrue, reason: a.message);
      await settleDown();
      final b = await st.saveJobAllocated('p', {
        'tarih': '2026-09-10',
        'title': 'Rear arms',
        'lines': [
          {
            'item': 'Bolts',
            'costIds': ['bolts'],
            'shares': {'bolts': 40.0},
          },
        ],
      });
      expect(b.ok, isTrue, reason: b.message);
      await settleDown();
      final c = await st.saveJobAllocated('p', {
        'tarih': '2026-09-11',
        'title': 'Third',
        'lines': [
          {
            'item': 'Bolts',
            'costIds': ['bolts'],
            'shares': {'bolts': 1.0},
          },
        ],
      });
      expect(c.ok, isFalse);
      expect(c.message, contains('already shared out'));
      final jobs = await carDoc(db, 'p').collection('jobs').get();
      expect(jobs.docs.length, 2);
      final cost = (await carDoc(
        db,
        'p',
      ).collection('costs').doc('bolts').get()).data()!;
      expect((cost['alloc'] as List).toSet(), {a.id, b.id});
      expect(cost['allocRev'], 2);
      expect(cost['tutar'], 100.0);
    });

    test(
      'a job this device has not seen yet still counts (alloc list)',
      () async {
        final (db, st) = await struts();
        // Another device's job, written straight to the database, with the
        // cost's alloc list updated as that device would.
        await carDoc(db, 'p').collection('jobs').doc('other').set({
          'title': 'Other device',
          'tarih': '2026-09-02',
          'lines': [
            {
              'item': 'Bolts',
              'costIds': ['bolts'],
            },
          ],
        });
        await carDoc(db, 'p').collection('costs').doc('bolts').update({
          'alloc': ['other'],
          'allocRev': 1,
        });
        // This device's store has not caught up: drop the job from its view.
        st.jobs['p'] = const [];
        final r = await st.saveJobAllocated(
          'p',
          strutJob([
            {
              'item': 'Bolts',
              'costIds': ['bolts'],
            },
          ]),
        );
        expect(r.ok, isFalse);
        expect(r.message, contains('already shared out'));
      },
    );

    test('unlinking releases the cost', () async {
      final (db, st) = await struts();
      final a = await st.saveJobAllocated(
        'p',
        strutJob([
          {
            'item': 'Bolts',
            'costIds': ['bolts'],
          },
        ]),
      );
      await settleDown();
      final u = await st.saveJobAllocated(
        'p',
        strutJob([
          {'item': 'Bolts'},
        ]),
        id: a.id,
      );
      expect(u.ok, isTrue, reason: u.message);
      final cost = (await carDoc(
        db,
        'p',
      ).collection('costs').doc('bolts').get()).data()!;
      expect(cost['alloc'], isEmpty);
      expect(cost['allocRev'], 2);
    });
  });

  group('taking part of a cost already used in full (UAT V-28)', () {
    test('withShare brings the later line down first and unlinks at 0', () {
      final d = {
        'title': 'A',
        'lines': [
          {
            'item': 'x',
            'costIds': ['c'],
            'shares': {'c': 30.0},
          },
          {
            'item': 'y',
            'costIds': ['c', 'd'],
          },
        ],
      };
      // Uses 30 + 100 = 130 of a 100 cost (shape only); bring to 50.
      final r = withShare(d, 'c', 100, 50);
      expect(jobShare(r, 'c', 100), 50);
      final l = r['lines'] as List;
      expect(l[0]['shares'], {'c': 30.0});
      expect(l[1]['shares'], {'c': 20.0});
      final z = withShare(d, 'c', 100, 0);
      expect(jobShare(z, 'c', 100), 0);
      expect((z['lines'] as List)[1]['costIds'], ['d']);
      expect(d['lines'], hasLength(2)); // the input is not changed
      expect(((d['lines'] as List)[1] as Map)['shares'], isNull);
    });

    test('a new job takes 40 from a job that used the whole cost', () async {
      final (db, st) = await struts();
      final a = await st.saveJobAllocated(
        'p',
        strutJob([
          {
            'item': 'Bolts',
            'costIds': ['bolts'],
          },
        ]),
      );
      expect(a.ok, isTrue, reason: a.message);
      await settleDown();
      final b = await st.saveJobAllocated(
        'p',
        {
          'tarih': '2026-09-10',
          'title': 'Rear arms',
          'lines': [
            {
              'item': 'Bolts',
              'costIds': ['bolts'],
              'shares': {'bolts': 40.0},
            },
          ],
        },
        takeFrom: {
          a.id: {'bolts': 40.0},
        },
      );
      expect(b.ok, isTrue, reason: b.message);
      final ja = (await carDoc(
        db,
        'p',
      ).collection('jobs').doc(a.id).get()).data()!;
      expect(jobShare(ja, 'bolts', 100), 60);
      expect(ja['title'], 'Front strut replacement');
      final cost = (await carDoc(
        db,
        'p',
      ).collection('costs').doc('bolts').get()).data()!;
      expect(cost['tutar'], 100.0);
      expect((cost['alloc'] as List).toSet(), {a.id, b.id});
    });

    test('taking all of it unlinks the cost from the other job', () async {
      final (db, st) = await struts();
      final a = await st.saveJobAllocated(
        'p',
        strutJob([
          {
            'item': 'Bolts',
            'costIds': ['bolts'],
          },
        ]),
      );
      await settleDown();
      final b = await st.saveJobAllocated(
        'p',
        {
          'tarih': '2026-09-10',
          'title': 'Rear arms',
          'lines': [
            {
              'item': 'Bolts',
              'costIds': ['bolts'],
            },
          ],
        },
        takeFrom: {
          a.id: {'bolts': 100.0},
        },
      );
      expect(b.ok, isTrue, reason: b.message);
      final ja = (await carDoc(
        db,
        'p',
      ).collection('jobs').doc(a.id).get()).data()!;
      expect(jobShare(ja, 'bolts', 100), 0);
      expect((ja['lines'] as List).first['item'], 'Bolts');
      final cost = (await carDoc(
        db,
        'p',
      ).collection('costs').doc('bolts').get()).data()!;
      expect(cost['alloc'], [b.id]);
    });

    test('taking more than the other job still has is refused', () async {
      final (db, st) = await struts();
      final a = await st.saveJobAllocated(
        'p',
        strutJob([
          {
            'item': 'Bolts',
            'costIds': ['bolts'],
            'shares': {'bolts': 30.0},
          },
        ]),
      );
      await settleDown();
      final b = await st.saveJobAllocated(
        'p',
        {
          'tarih': '2026-09-10',
          'title': 'Rear arms',
          'lines': [
            {
              'item': 'Bolts',
              'costIds': ['bolts'],
              'shares': {'bolts': 100.0},
            },
          ],
        },
        takeFrom: {
          a.id: {'bolts': 50.0},
        },
      );
      expect(b.ok, isFalse);
      final ja = (await carDoc(
        db,
        'p',
      ).collection('jobs').doc(a.id).get()).data()!;
      expect(jobShare(ja, 'bolts', 100), 30);
      expect(
        (await carDoc(db, 'p').collection('jobs').get()).docs,
        hasLength(1),
      );
    });
  });
}
