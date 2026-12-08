// v0.22.2 corrective release (audit IV-01…IV-05, board approval 20:26Z):
// protected deletion, strict offline linking and source-key claims. Pure
// rules plus runs of the real Store on a disposable in-memory Firestore
// (fake_cloud_firestore). No live data is touched. "Offline" is a fake
// whose transactions fail the way Firestore's do without a connection.
import 'package:carprojects/car_files.dart';
import 'package:carprojects/importer.dart';
import 'package:carprojects/integrity.dart';
import 'package:carprojects/protect.dart';
import 'package:carprojects/reimport.dart';
import 'package:carprojects/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

const uid = 'u';

/// A database that can lose its connection: transactions (which need the
/// server) then fail; plain writes still go to the local copy.
class Db extends FakeFirebaseFirestore {
  bool offline = false;

  /// Transactions started so far, and the one (1-based) to fail as if the
  /// connection dropped in the middle of a run.
  int txCount = 0;
  int? failTx;
  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> transactionHandler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) {
    txCount++;
    if (offline || txCount == failTx) {
      return Future.error(
        FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
      );
    }
    return super.runTransaction(
      transactionHandler,
      timeout: timeout,
      maxAttempts: maxAttempts,
    );
  }
}

/// No files (the car has none).
class NoFiles implements FileStore {
  @override
  Future<List<String>> listAll(String folder) async => const [];
  @override
  Future<void> delete(String path) async {}
  @override
  String? pathOf(String url) => null;
}

Future<void> settleDown() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

DocumentReference<Map<String, dynamic>> carRef(Db db, String c) =>
    db.collection('users').doc(uid).collection('garage').doc(c);
CollectionReference<Map<String, dynamic>> col(Db db, String name) =>
    db.collection('users').doc(uid).collection(name);

Store storeOn(Db db) {
  final st = Store(uid, db: db)
    ..syncWait = const Duration(milliseconds: 200)
    ..serverGet = (q) => q.get();
  st.start();
  return st;
}

Future<(Db, Store)> boot([Future<void> Function(Db db)? seed]) async {
  final db = Db();
  await carRef(db, 'p').set({'name': '997', 'currency': 'EUR', 'ord': 1});
  if (seed != null) await seed(db);
  final st = storeOn(db);
  await settleDown();
  return (db, st);
}

DelTarget budgetTarget(Store st, String id) => DelTarget(
  ref: st.budgetRef('p').doc(id),
  key: refKey(XlKind.budget, 'p', id),
  label: 'Budget $id',
  keep: (_) => const [],
);

Map<String, dynamic> cost(int no, String item, {String budget = ''}) => {
  'id': 'x$no',
  'no': no,
  'item': item,
  'tutar': 10.0 * no,
  'pb': 'USD',
  'tarih': '2025-01-${'$no'.padLeft(2, '0')}',
  'type': 'restoration',
  if (budget.isNotEmpty) 'budget': budget,
  'src': 'xlsx',
};

/// A record as an earlier import left it.
Map<String, dynamic> imported(XlKind k, Map<String, dynamic> row) {
  final r = {...row}..remove('id');
  return {
    ...r,
    'srcKey': srcKeyOf(k, row),
    'fp': fpOf(k, row),
    'xl': {for (final f in xlFields[k]!) f: row[f]},
  };
}

Future<List<Map<String, dynamic>>> claims(Db db) async => [
  for (final d in (await carRef(db, 'p').collection('xlkeys').get()).docs)
    d.data(),
];

void main() {
  group('pure rules', () {
    const k = XlKind.cost;
    ClaimStep step({
      Map<String, dynamic>? claim,
      Set<String> valid = const {},
      bool isNew = true,
      bool separate = false,
      String run = 'r2',
      String doc = 'n',
    }) => claimFor(
      k: k,
      key: 'Harcamalar/No 5',
      docId: doc,
      run: run,
      isNew: isNew,
      separate: separate,
      claim: claim,
      valid: valid,
    );
    final held = {
      'kind': 'cost',
      'key': 'Harcamalar/No 5',
      'record': 'a',
      'also': <String>[],
      'run': 'r1',
    };

    test('a free key is taken by the new record', () {
      final s = step();
      expect(s, isA<ClaimSet>());
      expect((s as ClaimSet).data['record'], 'n');
    });
    test('a key held by another run refuses a second new record', () {
      expect(step(claim: held, valid: {'a'}), isA<ClaimTaken>());
    });
    test('rows of the same run share the key (also)', () {
      final s = step(claim: held, valid: {'a'}, run: 'r1') as ClaimSet;
      expect(s.data['record'], 'a');
      expect(s.data['also'], ['n']);
    });
    test('a row you approved as separate joins the holders', () {
      final s = step(claim: held, valid: {'a'}, separate: true) as ClaimSet;
      expect(claimMembers(s.data), ['a', 'n']);
    });
    test('a claim whose holders are gone is free again', () {
      final s = step(claim: held, valid: const {}) as ClaimSet;
      expect(claimMembers(s.data), ['n']);
    });
    test('an update never fails: it joins the holders', () {
      final s = step(claim: held, valid: {'a'}, isNew: false) as ClaimSet;
      expect(claimMembers(s.data), ['a', 'n']);
    });
    test('primary deleted: a surviving member becomes the primary', () {
      final c = {
        ...held,
        'also': ['b', 'c'],
      };
      final next = claimWithout(c, 'a', {'a', 'b', 'c'})!;
      expect(next['record'], 'b');
      expect(next['also'], ['c']);
      expect(claimWithout(c, 'a', {'a'}), isNull);
    });
    test('added links: only what the save adds is checked', () {
      final before = {'budget': 'b1'};
      expect(addedLinks('cost', 'p', before, {'budget': 'b1'}), isEmpty);
      expect(addedLinks('cost', 'p', before, {'budget': 'b2'}), {
        refKey(XlKind.budget, 'p', 'b2'),
      });
      expect(
        addedLinks('car', 'p', null, {
          'spec': [
            {
              'key': 'Drive',
              'evidence': ['lib:d1', 'photo:x'],
            },
          ],
        }),
        {libKey('d1')},
      );
      expect(
        addedLinks('job', 'p', null, {
          'maint': ['m1'],
        }),
        {refKey(XlKind.maint, 'p', 'm1')},
      );
    });
    test('record hash ignores the mark and 2 vs 2.0', () {
      expect(
        recordHash({'a': 2, 'b': 'x'}),
        recordHash({
          'b': 'x',
          'a': 2.0,
          markField: {'run': 'r'},
        }),
      );
      expect(recordHash({'a': 1}), isNot(recordHash({'a': 2})));
    });
    test('never "Nothing was deleted" when something is unconfirmed', () {
      const o = ProtectedOutcome(
        'r',
        SyncState.pending,
        unconfirmed: 2,
        error: 'the server has not answered yet',
      );
      expect(o.nothingDeleted, isFalse);
      expect(o.message, isNot(contains('Nothing was deleted')));
      const p = ProtectedOutcome(
        'r',
        SyncState.failed,
        deleted: ['a'],
        notSent: 3,
        error: 'refused',
      );
      expect(p.message, contains('1 deleted'));
      expect(p.message, isNot(contains('Nothing was deleted')));
    });
  });

  group('protected deletion (IV-01, IV-04, IV-05)', () {
    Future<(Db, Store)> withBudget() => boot((db) async {
      await carRef(
        db,
        'p',
      ).collection('budget').doc('b1').set({'item': 'Paint', 'tutar': 100});
    });

    test('an unlinked record is deleted; the run log says done', () async {
      final (db, st) = await withBudget();
      final r = await st.protectedDelete(
        [budgetTarget(st, 'b1')],
        of: 'test',
        what: 'Deleting',
      );
      expect(r.state, SyncState.confirmed);
      expect(r.deleted, ['Budget b1']);
      expect(
        (await carRef(db, 'p').collection('budget').doc('b1').get()).exists,
        isFalse,
      );
      final log = (await col(db, 'migrations').doc(r.run).get()).data()!;
      expect(log['kind'], 'protected-delete');
      expect(log['status'], 'done');
    });

    test(
      'a link on the server keeps the record and takes the mark off',
      () async {
        final (db, st) = await withBudget();
        await carRef(db, 'p').collection('costs').doc('c1').set({
          'item': 'Deposit',
          'budget': 'b1',
        });
        final r = await st.protectedDelete(
          [budgetTarget(st, 'b1')],
          of: 'test',
          what: 'Deleting',
        );
        expect(r.deleted, isEmpty);
        expect(r.kept.single, contains('used by a cost'));
        final b = (await carRef(db, 'p').collection('budget').doc('b1').get());
        expect(b.exists, isTrue);
        expect(b.data()!.containsKey(markField), isFalse);
      },
    );

    test('offline: nothing is deleted and the outcome says so', () async {
      final (db, st) = await withBudget();
      db.offline = true;
      final r = await st.protectedDelete(
        [budgetTarget(st, 'b1')],
        of: 'test',
        what: 'Deleting',
      );
      expect(r.state, SyncState.failed);
      expect(r.message, startsWith('Nothing was deleted'));
      expect(
        (await carRef(db, 'p').collection('budget').doc('b1').get()).exists,
        isTrue,
      );
    });

    /// A run that stopped after marking b1 (its device went away).
    Future<String> interrupted(Db db, {required int ageMin}) async {
      final at = DateTime.now()
          .subtract(Duration(minutes: ageMin))
          .millisecondsSinceEpoch;
      final ref = carRef(db, 'p').collection('budget').doc('b1');
      final now = (await ref.get()).data()!;
      await col(db, 'migrations').doc('run1').set({
        'kind': 'protected-delete',
        'of': 'test',
        'what': 'Deleting',
        'at': '2026-12-07T20:00:00',
        'status': 'running',
        'targets': [
          {
            'path': ref.path,
            'key': refKey(XlKind.budget, 'p', 'b1'),
            'label': 'Budget b1',
            'xl': 'budget',
            'car': 'p',
          },
        ],
        'marked': {ref.path.replaceAll('/', '~'): recordHash(now)},
      });
      await ref.update({
        markField: {'run': 'run1', 'at': at, 'by': 'other'},
      });
      return 'run1';
    }

    test('marks that expire during a slow run leave it interrupted', () async {
      final (db, st) = await withBudget();
      st.protectTtl = const Duration(milliseconds: 50);
      st.serverGet = (q) async {
        await Future<void>.delayed(const Duration(milliseconds: 120));
        return q.get();
      };
      final r = await st.protectedDelete(
        [budgetTarget(st, 'b1')],
        of: 'test',
        what: 'Deleting',
      );
      expect(r.deleted, isEmpty);
      expect(r.kept.single, contains('protection expired'));
      await settleDown();
      final log = (await st.migrations()).firstWhere((m) => m.id == r.run);
      expect(st.isInterrupted(log), isTrue);
      st.serverGet = (q) => q.get();
      st.protectTtl = markTtl;
      final f = await st.finishProtected(log);
      expect(f.deleted, ['Budget b1']);
    });

    test('a link to a record being deleted is refused, entries kept', () async {
      final (db, st) = await withBudget();
      await interrupted(db, ageMin: 1);
      await settleDown();
      final r = await st.saveCostChecked('p', {
        'item': 'Deposit',
        'tutar': 50,
        'pb': 'USD',
        'tarih': '2026-12-07',
        'budget': 'b1',
      });
      expect(r.ok, isFalse);
      expect(r.message, contains('is being deleted'));
      expect(r.message, contains('Your entries are still here'));
      expect((await carRef(db, 'p').collection('costs').get()).docs, isEmpty);
    });

    test('saving without a new link still works offline', () async {
      final (db, st) = await withBudget();
      db.offline = true;
      final r = await st.saveCostChecked('p', {
        'item': 'Wax',
        'tutar': 5,
        'pb': 'USD',
        'tarih': '2026-12-07',
      });
      expect(r.ok, isTrue);
      await settleDown();
      expect(
        (await carRef(db, 'p').collection('costs').get()).docs,
        hasLength(1),
      );
    });

    test(
      'adding a link offline is refused (strict), nothing written',
      () async {
        final (db, st) = await withBudget();
        db.offline = true;
        final r = await st.saveCostChecked('p', {
          'item': 'Deposit',
          'tutar': 50,
          'pb': 'USD',
          'tarih': '2026-12-07',
          'budget': 'b1',
        });
        expect(r.ok, isFalse);
        expect(r.message, contains('needs a connection'));
        await settleDown();
        expect((await carRef(db, 'p').collection('costs').get()).docs, isEmpty);
      },
    );

    test(
      'expired mark: links go ahead; Finish re-checks and keeps it',
      () async {
        final (db, st) = await withBudget();
        final run = await interrupted(db, ageMin: 11);
        await settleDown();
        // Linked after the mark expired, before anyone resumes the run.
        final l = await st.saveCostChecked('p', {
          'item': 'Deposit',
          'tutar': 50,
          'pb': 'USD',
          'tarih': '2026-12-07',
          'budget': 'b1',
        });
        expect(l.ok, isTrue);
        await settleDown();
        final m = (await st.migrations()).firstWhere((x) => x.id == run);
        expect(st.isInterrupted(m), isTrue);
        final r = await st.finishProtected(m);
        expect(r.deleted, isEmpty);
        expect(r.kept.single, contains('used by a cost'));
        expect(
          (await carRef(db, 'p').collection('budget').doc('b1').get()).exists,
          isTrue,
        );
        final old = (await col(db, 'migrations').doc(run).get()).data()!;
        expect(old['status'], 'superseded');
        expect(old['by'], r.run);
      },
    );

    test('Finish with nothing changed deletes with fresh protection', () async {
      final (db, st) = await withBudget();
      final run = await interrupted(db, ageMin: 11);
      await settleDown();
      final m = (await st.migrations()).firstWhere((x) => x.id == run);
      final r = await st.finishProtected(m);
      expect(r.deleted, ['Budget b1']);
      expect(r.run, isNot(run));
      // A second Finish of the same run cannot start a competing run.
      final again = await st.finishProtected(m);
      expect(again.state, SyncState.failed);
      expect(again.deleted, isEmpty);
    });

    test(
      'Finish keeps a record edited after the first run marked it',
      () async {
        final (db, st) = await withBudget();
        final run = await interrupted(db, ageMin: 11);
        await carRef(
          db,
          'p',
        ).collection('budget').doc('b1').update({'tutar': 120});
        await settleDown();
        final m = (await st.migrations()).firstWhere((x) => x.id == run);
        final r = await st.finishProtected(m);
        expect(r.deleted, isEmpty);
        expect(r.kept.single, contains('changed since the first try'));
      },
    );

    test('Cancel: marks go, nothing more is deleted, Finish refused', () async {
      final (db, st) = await withBudget();
      final run = await interrupted(db, ageMin: 1);
      await settleDown();
      final m = (await st.migrations()).firstWhere((x) => x.id == run);
      expect(await st.cancelProtected(m), SyncState.confirmed);
      final b = (await carRef(db, 'p').collection('budget').doc('b1').get());
      expect(b.data()!.containsKey(markField), isFalse);
      final log = (await col(db, 'migrations').doc(run).get()).data()!;
      expect(log['status'], 'cancelled');
      final r = await st.finishProtected(m);
      expect(r.deleted, isEmpty);
      expect(b.reference.path, isNotEmpty);
      expect(
        (await carRef(db, 'p').collection('budget').doc('b1').get()).exists,
        isTrue,
      );
    });

    test('a mark of a cancelled run no longer blocks links', () async {
      final (db, st) = await withBudget();
      await interrupted(db, ageMin: 1);
      await col(db, 'migrations').doc('run1').update({'status': 'cancelled'});
      await settleDown();
      final r = await st.saveCostChecked('p', {
        'item': 'Deposit',
        'tutar': 50,
        'pb': 'USD',
        'tarih': '2026-12-07',
        'budget': 'b1',
      });
      expect(r.ok, isTrue);
    });

    test('IV-04: undo of a moved tick needs a connection', () async {
      final (db, st) = await boot((db) async {
        await carRef(db, 'p').collection('maint').doc('m1').set({
          'item': 'Brake fluid',
          'done': ['2024|95000'],
          'ord': 1,
        });
      });
      await st.moveDone('p', st.maintOf('p').single, '2024|95000');
      await settleDown();
      final x = st.maintOf('p').single.doneMoved.single;
      db.offline = true;
      final (s, why) = await st.undoMoveDone('p', st.maintOf('p').single, x);
      expect(s, SyncState.failed);
      expect(why.single, contains('needs a connection'));
      db.offline = false;
      await settleDown();
      final jobs = (await carRef(db, 'p').collection('jobs').get()).docs;
      expect(jobs, hasLength(1), reason: 'the Work done record stays');
    });
  });

  // Board response 2026-12-08, §1.2: marks of a run whose second batch
  // failed. The run is logged `failed`, so it is not offered for Finish;
  // its leftover marks no longer block links; running the deletion again
  // re-checks every record and keeps changed or newly linked ones.
  group('multi-batch marking that fails part way', () {
    test('batch 2 fails: run failed, marks inactive, re-run safe', () async {
      final (db, st) = await boot((db) async {
        final b = carRef(db, 'p').collection('budget');
        for (var i = 0; i < 150; i++) {
          await b.doc('b$i').set({'item': 'Line $i', 'tutar': i});
        }
      });
      List<DelTarget> targets() => [
        for (var i = 0; i < 150; i++)
          DelTarget(
            ref: st.budgetRef('p').doc('b$i'),
            key: refKey(XlKind.budget, 'p', 'b$i'),
            label: 'Budget b$i',
            // The caller's rule: only delete what is still as imported.
            keep: (d) => d['item'] == 'Line $i' ? const [] : ['changed'],
          ),
      ];

      // 1 = run log, 2 = marks of b0..b99, 3 = marks of b100..b149.
      db.failTx = 3;
      final r1 = await st.protectedDelete(
        targets(),
        of: 'test',
        what: 'Deleting',
      );
      db.failTx = null;
      expect(r1.state, SyncState.failed);
      expect(r1.deleted, isEmpty);
      await settleDown();
      final log1 = (await st.migrations()).firstWhere((m) => m.id == r1.run);
      expect(log1.status, 'failed');
      expect(st.isInterrupted(log1), isFalse, reason: 'no Finish offered');
      final b0 = carRef(db, 'p').collection('budget').doc('b0');
      expect(
        Mark.of((await b0.get()).data())?.run,
        r1.run,
        reason: 'batch 1 marks stay on the records',
      );
      expect(
        Mark.of(
          (await carRef(db, 'p').collection('budget').doc('b120').get()).data(),
        ),
        isNull,
      );

      // The leftover mark is inactive: a new link to b0 is accepted.
      final link = await st.saveCostChecked('p', {
        'item': 'Deposit',
        'tutar': 5,
        'pb': 'USD',
        'tarih': '2026-12-08',
        'budget': 'b0',
      });
      expect(link.ok, isTrue);
      // Another device changes b1 meanwhile.
      await carRef(
        db,
        'p',
      ).collection('budget').doc('b1').update({'item': 'Line 1 (edited)'});
      await settleDown();

      // Recovery = start the deletion again (not Finish).
      final r2 = await st.protectedDelete(
        targets(),
        of: 'test',
        what: 'Deleting',
      );
      expect(r2.state, SyncState.confirmed);
      expect(r2.deleted, hasLength(148));
      expect(r2.kept.join('\n'), contains('Budget b0'));
      expect(r2.kept.join('\n'), contains('Budget b1: changed'));
      final left = (await carRef(db, 'p').collection('budget').get()).docs;
      expect(left.map((d) => d.id).toSet(), {'b0', 'b1'});
      final byId = {for (final d in left) d.id: d.data()};
      // b0 was marked again by the second run, then unmarked.
      expect(byId['b0']!.containsKey(markField), isFalse);
      // b1 was refused before marking, so the failed run's inactive mark
      // stays on it (residual, recorded in the register): it blocks nothing.
      expect(Mark.of(byId['b1'])?.run, r1.run);
      final again = await st.saveCostChecked('p', {
        'item': 'Deposit 2',
        'tutar': 5,
        'pb': 'USD',
        'tarih': '2026-12-08',
        'budget': 'b1',
      });
      expect(again.ok, isTrue);
    });
  });

  group('IV-05 and strict linking in other editors', () {
    test('undo of a document copy needs a connection', () async {
      final (db, st) = await boot((db) async {
        await carRef(db, 'p').collection('docs').doc('d1').set({
          'kind': 'Manual',
          'title': 'Manual',
          'url': 'https://store/users/u/cars/p/docs/d1.pdf',
        });
      });
      final (s0, _) = await st.runDocCopy(
        docCopyPlan('p', st.carDocsOf('p'), st.library),
      );
      expect(s0, SyncState.confirmed);
      await settleDown();
      final log = (await st.migrations()).single;
      db.offline = true;
      final (s, why) = await st.undoDocCopy(log);
      expect(s, SyncState.failed);
      expect(why.join(' '), contains('connection'));
      db.offline = false;
      expect((await col(db, 'library').doc('d1').get()).exists, isTrue);
    });

    test('Work done linked to a plan item being deleted is refused', () async {
      final (db, st) = await boot((db) async {
        await carRef(
          db,
          'p',
        ).collection('maint').doc('m1').set({'item': 'Oil', 'ord': 1});
        await col(
          db,
          'migrations',
        ).doc('run1').set({'kind': 'protected-delete', 'status': 'running'});
        await carRef(db, 'p').collection('maint').doc('m1').update({
          markField: {
            'run': 'run1',
            'at': DateTime.now().millisecondsSinceEpoch,
            'by': 'x',
          },
        });
      });
      final r = await st.saveJobChecked('p', {
        'tarih': '2026-12-07',
        'title': 'Oil change',
        'maint': ['m1'],
      });
      expect(r.ok, isFalse);
      expect(r.message, contains('the maintenance item is being deleted'));
      expect((await carRef(db, 'p').collection('jobs').get()).docs, isEmpty);
    });

    test('evidence link to a missing library document is refused', () async {
      final (_, st) = await boot();
      final r = await st.saveSpecChecked('p', {
        'spec': [
          {
            'key': 'Drive',
            'evidence': ['lib:nope'],
          },
        ],
      });
      expect(r.ok, isFalse);
      expect(r.message, contains('the library document no longer exists'));
    });
  });

  group('source-key claims (IV-02)', () {
    Future<ImportOutcome> importRows(
      Store st,
      List<Map<String, dynamic>> rows, {
      ReimportPlan? preview,
      ReimportChoices? choices,
    }) {
      final p = ImportPlan('f.xlsx')..costs.addAll(rows);
      return st.applyImport(
        p,
        preview ?? st.planImport(p, 'p'),
        choices ?? ReimportChoices(),
        carId: 'p',
      );
    }

    test('the same new row from two devices is added once', () async {
      final (db, a) = await boot();
      final b = storeOn(db);
      await settleDown();
      final p = ImportPlan('f.xlsx')..costs.add(cost(5, 'Pump'));
      final pa = a.planImport(p, 'p');
      final pb = b.planImport(p, 'p');
      // Device A's import lands after B checked the server and before B's
      // records are written: the window of IV-02.
      b.beforeImportWrite = () async {
        await a.applyImport(p, pa, ReimportChoices(), carId: 'p');
      };
      final r = await b.applyImport(p, pb, ReimportChoices(), carId: 'p');
      expect(r.skipped.join(' '), contains('imported meanwhile'));
      expect(
        (await carRef(db, 'p').collection('costs').get()).docs,
        hasLength(1),
      );
      expect((await claims(db)).single['key'], 'Harcamalar/No 5');
    });

    test('a record imported before claims existed holds its key', () async {
      final (db, a) = await boot();
      final p = ImportPlan('f.xlsx')..costs.add(cost(5, 'Pump'));
      final preview = a.planImport(p, 'p'); // shows the row as new
      // Meanwhile an older app version imports the same row, no claim.
      a.beforeImportWrite = () => carRef(db, 'p')
          .collection('costs')
          .doc('old')
          .set(imported(XlKind.cost, cost(5, 'Pump')));
      final r = await a.applyImport(p, preview, ReimportChoices(), carId: 'p');
      expect(r.skipped.join(' '), contains('imported meanwhile'));
      final docs = (await carRef(db, 'p').collection('costs').get()).docs;
      expect(docs.map((d) => d.id), ['old']);
    });

    test('renumbered: the old key is released, the new one held', () async {
      final (db, st) = await boot();
      await importRows(st, [cost(5, 'Pump')]);
      await settleDown();
      expect((await claims(db)).single['key'], 'Harcamalar/No 5');
      // The same purchase is now row 6 in the workbook.
      final r = await importRows(st, [
        {...cost(5, 'Pump'), 'no': 6},
      ]);
      await settleDown();
      final cs = await claims(db);
      final docs = (await carRef(db, 'p').collection('costs').get()).docs;
      // Matched as the same record (same date, amount, currency) and
      // renumbered in place: the old key is released, the new one held.
      expect(docs, hasLength(1));
      expect(cs.map((c) => c['key']), ['Harcamalar/No 6']);
      expect(cs.single['record'], docs.single.id);
      expect(r.state, SyncState.confirmed);
    });

    test('primary deleted: the surviving duplicate keeps the key', () async {
      final (db, st) = await boot((db) async {
        final c = carRef(db, 'p');
        await c
            .collection('costs')
            .doc('a')
            .set(imported(XlKind.cost, cost(5, 'Pump')));
        await c
            .collection('costs')
            .doc('b')
            .set(imported(XlKind.cost, cost(5, 'Pump')));
        await c
            .collection('xlkeys')
            .doc(claimIdOf(XlKind.cost, 'Harcamalar/No 5'))
            .set({
              'kind': 'cost',
              'key': 'Harcamalar/No 5',
              'record': 'a',
              'also': ['b'],
              'run': 'r0',
            });
      });
      final r = await st.protectedDelete(
        [
          DelTarget(
            ref: st.costsRef('p').doc('a'),
            key: refKey(XlKind.cost, 'p', 'a'),
            label: 'Cost a',
            keep: (_) => const [],
            xl: XlKind.cost,
            car: 'p',
          ),
        ],
        of: 'test',
        what: 'Deleting',
      );
      expect(r.deleted, ['Cost a']);
      final c = (await claims(db)).single;
      expect(c['record'], 'b');
      expect(c['also'], isEmpty);
      // So the row cannot come back as a third record.
      final p = ImportPlan('f.xlsx')..costs.add(cost(5, 'Pump'));
      final b2 = storeOn(db);
      await settleDown();
      await b2.applyImport(
        p,
        b2.planImport(p, 'p'),
        ReimportChoices(),
        carId: 'p',
      );
      final docs = (await carRef(db, 'p').collection('costs').get()).docs;
      expect(docs.map((d) => d.id), ['b']);
    });

    test('last holder deleted: the key is free again', () async {
      final (db, st) = await boot();
      await importRows(st, [cost(5, 'Pump')]);
      await settleDown();
      final id = st.costsOf('p').single.id;
      final r = await st.protectedDelete(
        [
          DelTarget(
            ref: st.costsRef('p').doc(id),
            key: refKey(XlKind.cost, 'p', id),
            label: 'Cost',
            keep: (_) => const [],
            xl: XlKind.cost,
            car: 'p',
          ),
        ],
        of: 'test',
        what: 'Deleting',
      );
      expect(r.deleted, hasLength(1));
      expect(await claims(db), isEmpty);
    });

    test('interrupted import: run again, nothing doubled', () async {
      final (db, st) = await boot();
      final rows = [for (var i = 1; i <= 150; i++) cost(i, 'Part $i')];
      st.onImportTx = (n) async {
        if (n == 1) throw StateError('connection lost');
      };
      final r1 = await importRows(st, rows);
      expect(r1.state, SyncState.failed);
      await settleDown();
      expect(
        (await carRef(db, 'p').collection('costs').get()).docs,
        hasLength(100),
      );
      st.onImportTx = null;
      await importRows(st, rows);
      await settleDown();
      expect(
        (await carRef(db, 'p').collection('costs').get()).docs,
        hasLength(150),
      );
      expect(await claims(db), hasLength(150));
    });
  });

  group('IV-03 car delete that stops part way', () {
    test('partial: counted, logged, offered to finish', () async {
      final (db, st) = await boot((db) async {
        for (var i = 0; i < 450; i++) {
          await carRef(db, 'p').collection('costs').doc('c$i').set({'i': i});
        }
      });
      var n = 0;
      st.commitBatch = (b, i) {
        n++;
        if (i == 1) return Future.error(Exception('permission-denied'));
        return b.commit();
      };
      final r = await st.deleteCar('p', files: NoFiles());
      expect(r.records, SyncState.failed);
      expect(r.batchesDone, 1);
      expect(r.batches, 2);
      expect(r.partial, isTrue);
      expect(n, greaterThanOrEqualTo(2));
      final log = (await col(db, 'migrations').get()).docs
          .map((d) => d.data())
          .firstWhere((d) => d['kind'] == 'car-files');
      expect(log['ok'], [0]);
      expect(log['failed'], [1]);
      expect((await carRef(db, 'p').get()).exists, isTrue);
    });
  });
}
