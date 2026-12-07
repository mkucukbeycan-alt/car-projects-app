// Batch C corrections (board review of v0.21.0: BC-01, BC-02, BC-03).
// Integration runs use a disposable in-memory Firestore; no live data.
import 'dart:async';

import 'package:carprojects/importer.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/packages.dart';
import 'package:carprojects/plan.dart';
import 'package:carprojects/reimport.dart';
import 'package:carprojects/screens/maint.dart' show dueText;
import 'package:carprojects/store.dart';
import 'package:carprojects/sync.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> settleDown() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

WishItem w(String id, {String status = 'Open', String parent = ''}) => WishItem(
  id,
  {'title': id, 'status': status, 'must': true, 'parent': parent},
);

void main() {
  group('BC-01 undated services: flagged, reachable, nothing invented', () {
    final oil = MaintItem('m1', {'item': 'Engine oil', 'years': 1});
    Job job(String id, String tarih, {int? km}) => Job(id, {
      'tarih': tarih,
      'title': 'Engine oil',
      'maint': ['m1'],
      'km': ?km,
    });

    test('the dated calculation stays the reference', () {
      final dated = job('j1', '2024-05-10');
      final before = dueOf(oil, '2026-12-07', jobs: [dated]);
      final after = dueOf(
        oil,
        '2026-12-07',
        jobs: [dated, job('j2', '', km: 90000)],
      );
      expect(after.state, before.state);
      expect(after.year, before.year);
      expect(after.last, before.last);
      expect(before.undated, 0);
      expect(after.undated, 1);
    });

    test('the due line says it is uncertain', () {
      final d = dueOf(
        oil,
        '2026-12-07',
        jobs: [job('j1', '2024-05-10'), job('j2', '')],
      );
      expect(dueText(d), contains('uncertain: 1 service with no date'));
      final clean = dueOf(oil, '2026-12-07', jobs: [job('j1', '2024-05-10')]);
      expect(dueText(clean), isNot(contains('uncertain')));
    });

    test('the undated records are listed for the item, unchanged', () {
      final u = job('j2', '', km: 90000);
      final other = Job('j3', {'tarih': '', 'title': 'Brakes', 'maint': []});
      final l = undatedDone(oil, [job('j1', '2024-05-10'), u, other]);
      expect(l.map((j) => j.id), ['j2']);
      expect(l.single.tarih, '', reason: 'no date invented');
      expect(l.single.km, 90000);
    });
  });

  test('BC-02 dropped tasks do not inflate a package', () {
    final all = [
      w('Coolant'),
      w('Pump', parent: 'Coolant'),
      w('Hoses', parent: 'Coolant', status: 'Done'),
      w('Old idea', parent: 'Coolant', status: 'Dropped'),
    ];
    final kids = childrenOf(all)['Coolant']!;
    expect(packageSummary(kids), '2 tasks · 1 done · 1 dropped');
    // Same tasks as the counters.
    expect(taskCount(all, (x) => true), 2);
    expect(
      packageSummary(kids.where((k) => k.status != 'Dropped').toList()),
      '2 tasks · 1 done',
    );
  });

  group('BC-03 car part saved, records refused or unanswered', () {
    const uid = 'u';
    Map<String, dynamic> cost(int no) => {
      'id': 'x$no',
      'no': no,
      'item': 'Part $no',
      'tutar': 1.0 * no,
      'pb': 'USD',
      'tarih': '2025-01-01',
      'type': 'restoration',
      'src': 'xlsx',
    };
    Future<(FakeFirebaseFirestore, Store)> setUp() async {
      final db = FakeFirebaseFirestore();
      await db.collection('users').doc(uid).collection('garage').doc('p').set({
        'name': '997',
        'faiz': .40,
        'xlSettings': {'faiz': .40},
      });
      final st = Store(uid, db: db)
        ..syncWait = const Duration(milliseconds: 40);
      st.serverGet = (q) => q.get();
      st.start();
      await settleDown();
      return (db, st);
    }

    ImportPlan sheet() => ImportPlan('f.xlsx')
      ..faiz = .42
      ..costs.addAll([cost(1), cost(2)]);
    final take = ReimportChoices()..fields['car/faiz'] = true;

    test(
      'settings saved, records refused: partial, never "not saved"',
      () async {
        final (db, st) = await setUp();
        st.onImportTx = (n) =>
            n == 0 ? Future.error(StateError('denied')) : Future.value();
        final p = sheet();
        final r = await st.applyImport(
          p,
          st.planImport(p, 'p'),
          take,
          carId: 'p',
          settings: st.settingsPlanFor(p, st.car('p')),
        );
        expect(r.run, ImportRun.partial);
        expect(r.state, SyncState.failed);
        expect(r.written, 0);
        expect(r.saved, ['car settings faiz']);
        final car = (await db.doc('users/$uid/garage/p').get()).data()!;
        expect(car['faiz'], .42, reason: 'really saved, and reported');
        expect(
          r.skipped.join(' '),
          contains('not written: the server refused'),
        );
      },
    );

    test('settings saved, records unanswered: partial and pending', () async {
      final (_, st) = await setUp();
      final slow = Completer<void>();
      st.onImportTx = (n) => n == 0 ? slow.future : Future.value();
      final p = sheet();
      final r = await st.applyImport(
        p,
        st.planImport(p, 'p'),
        take,
        carId: 'p',
        settings: st.settingsPlanFor(p, st.car('p')),
      );
      expect(r.run, ImportRun.partial);
      expect(r.state, SyncState.pending);
      expect(r.saved, ['car settings faiz']);
      expect(r.skipped.join(' '), contains('not confirmed yet'));
      slow.complete();
      await settleDown();
    });

    test('a new car, records refused: partial, the car is reported', () async {
      final (db, st) = await setUp();
      st.onImportTx = (n) =>
          n == 0 ? Future.error(StateError('denied')) : Future.value();
      final p = sheet();
      final r = await st.applyImport(
        p,
        st.planImport(p, null),
        ReimportChoices(),
        newName: 'Mustang',
      );
      expect(r.run, ImportRun.partial);
      expect(r.saved, ['the new car "Mustang"']);
      final car = (await db.doc('users/$uid/garage/${r.carId}').get());
      expect(car.exists, isTrue);
      expect(car.data()!['name'], 'Mustang');
    });

    test('nothing of the car changed, records refused: failed', () async {
      final (_, st) = await setUp();
      st.onImportTx = (n) =>
          n == 0 ? Future.error(StateError('denied')) : Future.value();
      final p = ImportPlan('f.xlsx')..costs.add(cost(1));
      final r = await st.applyImport(
        p,
        st.planImport(p, 'p'),
        ReimportChoices(),
        carId: 'p',
        settings: st.settingsPlanFor(p, st.car('p')),
      );
      expect(r.saved, isEmpty);
      expect(r.run, ImportRun.failed);
    });
  });
}
