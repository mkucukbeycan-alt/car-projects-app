// Batch A (audit ARC-03/04/05/07/08/11/12/13, AUD-18-01): integration
// tests on a disposable in-memory Firestore (fake_cloud_firestore). The
// real Store code runs end to end against it: listeners, batches,
// transactions. No live data is touched. Server answers that are hard to
// get from a fake (a write that stays pending, then is rejected; a batch
// that fails; a server read that fails) are made with the Store's test
// hooks commitBatch, syncWait and serverGet.
import 'dart:async';

import 'package:carprojects/car_files.dart';
import 'package:carprojects/integrity.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/packages.dart';
import 'package:carprojects/reimport.dart';
import 'package:carprojects/review.dart';
import 'package:carprojects/screens/jobs.dart' show jobTotal;
import 'package:carprojects/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_money/garage_money.dart';

/// Storage in memory.
class MemFiles implements FileStore {
  final Set<String> files;
  MemFiles(this.files);
  @override
  Future<List<String>> listAll(String folder) async => [
    for (final f in files)
      if (f.startsWith('$folder/')) f,
  ];
  @override
  Future<void> delete(String path) async => files.remove(path);
  @override
  String? pathOf(String url) =>
      url.startsWith('https://store/') ? url.substring(14) : null;
}

const uid = 'u';

/// Lets the store's listeners catch up with the fake database.
Future<void> settleDown() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Future<(FakeFirebaseFirestore, Store)> boot([
  Future<void> Function(FakeFirebaseFirestore db)? seed,
]) async {
  final db = FakeFirebaseFirestore();
  await db.collection('users').doc(uid).collection('garage').doc('p').set({
    'name': '997',
    'currency': 'EUR',
    'ord': 1,
  });
  await db.collection('users').doc(uid).collection('garage').doc('m').set({
    'name': 'Mustang',
    'ord': 2,
  });
  if (seed != null) await seed(db);
  final st = Store(uid, db: db)
    ..syncWait = const Duration(milliseconds: 200)
    // The fake has no separate server: a plain read stands for it.
    ..serverGet = (q) => q.get();
  st.start();
  await settleDown();
  return (db, st);
}

DocumentReference<Map<String, dynamic>> car(
  FakeFirebaseFirestore db,
  String c,
) => db.collection('users').doc(uid).collection('garage').doc(c);
CollectionReference<Map<String, dynamic>> col(
  FakeFirebaseFirestore db,
  String name,
) => db.collection('users').doc(uid).collection(name);

void main() {
  group('ARC-03 undo of a combine', () {
    Future<(FakeFirebaseFirestore, Store)> combined() async {
      final (db, st) = await boot((db) async {
        await car(db, 'p').collection('wish').doc('k').set({
          'title': 'Replace AOS',
          'note': 'Kayser AOS',
          'must': true,
          'status': 'Open',
        });
        await car(db, 'p').collection('wish').doc('d').set({
          'title': 'AOS Yenileme',
          'note': 'Budget 2027',
          'budget': 'b7',
          'status': 'Open',
        });
      });
      final w = st.wishOf('p');
      await st.combineWishes(
        'p',
        w.firstWhere((x) => x.id == 'k'),
        w.firstWhere((x) => x.id == 'd'),
        title: 'Replace AOS',
      );
      await settleDown();
      return (db, st);
    }

    WishItem wish(Store st, String id) =>
        st.wishOf('p').firstWhere((w) => w.id == id);

    test(
      'untouched survivor: undo needs no choices and restores both',
      () async {
        final (db, st) = await combined();
        final plan = undoCombinePlan(wish(st, 'd'), wish(st, 'k'));
        expect(plan.ok, isTrue);
        expect(plan.conflicts, isEmpty);
        final (s, msg) = await st.undoCombine('p', plan);
        expect(msg, isEmpty);
        expect(s, SyncState.confirmed);
        final k = (await car(
          db,
          'p',
        ).collection('wish').doc('k').get()).data()!;
        final d = (await car(
          db,
          'p',
        ).collection('wish').doc('d').get()).data()!;
        expect(k['note'], 'Kayser AOS');
        expect(k['budget'], isNull);
        expect(d['status'], 'Open');
        expect(d.containsKey('keepAfter'), isFalse);
      },
    );

    test('a note edited after the combine is kept unless reverted', () async {
      final (db, st) = await combined();
      await car(db, 'p').collection('wish').doc('k').update({
        'note': 'Kayser AOS ordered 5 Dec',
      });
      await settleDown();
      final plan = undoCombinePlan(wish(st, 'd'), wish(st, 'k'));
      expect(plan.conflicts.map((c) => c.field), ['note']);
      await st.undoCombine('p', plan);
      final k = (await car(db, 'p').collection('wish').doc('k').get()).data()!;
      expect(k['note'], 'Kayser AOS ordered 5 Dec'); // kept
      expect(k['budget'], isNull); // the combine's own change went back
      expect(k['also'], isNull);
    });

    test('reverting a conflicting field takes it back too', () async {
      final (db, st) = await combined();
      await car(db, 'p').collection('wish').doc('k').update({'status': 'Done'});
      await settleDown();
      final plan = undoCombinePlan(wish(st, 'd'), wish(st, 'k'));
      expect(plan.conflicts.single.field, 'status');
      await st.undoCombine('p', plan, revert: {'status'});
      final k = (await car(db, 'p').collection('wish').doc('k').get()).data()!;
      expect(k['status'], 'Open');
    });

    test('a change between the plan and the undo stops it', () async {
      final (db, st) = await combined();
      final plan = undoCombinePlan(wish(st, 'd'), wish(st, 'k'));
      await car(db, 'p').collection('wish').doc('k').update({'note': 'new'});
      final (s, msg) = await st.undoCombine('p', plan);
      expect(s, SyncState.failed);
      expect(msg, contains('changed while you were deciding'));
      final d = (await car(db, 'p').collection('wish').doc('d').get()).data()!;
      expect(d['status'], wishMerged); // nothing written
    });

    test('deleted survivor, chained and later merges are refused', () async {
      final (db, st) = await combined();
      final d = wish(st, 'd');
      expect(undoCombinePlan(d, null).refused, contains('no longer exists'));
      final chained = WishItem('k', {
        ...wish(st, 'k').data,
        'status': wishMerged,
        'mergedInto': 'z',
        'title': 'Replace AOS',
      });
      expect(undoCombinePlan(d, chained).refused, contains('Undo that'));
      final later = WishItem('k', {
        ...wish(st, 'k').data,
        'also': [
          ...(wish(st, 'k').data['also'] as List),
          {'id': 'x'},
        ],
      });
      expect(undoCombinePlan(d, later).refused, contains('later'));
    });

    test('a combine made before keepAfter asks for every differing field', () {
      final drop = WishItem('d', {
        'title': 'AOS Yenileme',
        'status': wishMerged,
        'mergedInto': 'k',
        'keepBefore': {'title': 'Replace AOS', 'note': 'a'},
      });
      final keep = WishItem('k', {
        'title': 'Replace AOS',
        'note': 'a\n\nFrom “AOS Yenileme”',
        'budget': 'b7',
      });
      final plan = undoCombinePlan(drop, keep);
      expect(plan.legacy, isTrue);
      expect(plan.conflicts.map((c) => c.field).toSet(), {'note', 'budget'});
      expect(plan.keepWith({'note', 'budget'}), {
        'title': 'Replace AOS',
        'note': 'a',
        'budget': null,
      });
    });
  });

  group('ARC-04 undo of a moved maintenance tick', () {
    Future<(FakeFirebaseFirestore, Store, String)> moved({
      Future<void> Function(FakeFirebaseFirestore db)? more,
    }) async {
      final (db, st) = await boot((db) async {
        await car(db, 'p').collection('maint').doc('m1').set({
          'item': 'Brake fluid',
          'done': ['2024|95000'],
          'ord': 1,
        });
        if (more != null) await more(db);
      });
      final m = st.maintOf('p').single;
      await st.moveDone('p', m, '2024|95000');
      await settleDown();
      final x = st.maintOf('p').single.doneMoved.single;
      return (db, st, x);
    }

    test(
      'untouched record is deleted; the year-only tick comes back',
      () async {
        final (db, st, x) = await moved();
        final (s, why) = await st.undoMoveDone('p', st.maintOf('p').single, x);
        expect(s, SyncState.confirmed);
        expect(why, isEmpty);
        expect((await car(db, 'p').collection('jobs').get()).docs, isEmpty);
        final m = (await car(
          db,
          'p',
        ).collection('maint').doc('m1').get()).data()!;
        expect(m['done'], ['2024|95000']);
        expect(m['doneMoved'], isEmpty);
      },
    );

    test('km changed later: the record stays, only unlinked', () async {
      final (db, st, x) = await moved();
      final jobId = x.split('→').last;
      await car(db, 'p').collection('jobs').doc(jobId).update({'km': 95100});
      await settleDown();
      final (_, why) = await st.undoMoveDone('p', st.maintOf('p').single, x);
      expect(why, ['km changed']);
      final j = (await car(db, 'p').collection('jobs').doc(jobId).get());
      expect(j.exists, isTrue);
      expect(j.data()!['maint'], isEmpty);
      expect(j.data()!['km'], 95100);
    });

    test('a record another item or a wish links to stays', () async {
      final (db, st, x) = await moved();
      final jobId = x.split('→').last;
      await car(db, 'p').collection('wish').doc('w').set({
        'title': 'Flush brakes',
        'job': jobId,
      });
      await settleDown();
      final (_, why) = await st.undoMoveDone('p', st.maintOf('p').single, x);
      expect(why, ['other records link to it']);
      expect(
        (await car(db, 'p').collection('jobs').doc(jobId).get()).exists,
        isTrue,
      );
    });

    test('reasons cover note, title, extra fields and shared links', () {
      final m = MaintItem('m1', {'item': 'Oil'});
      final j = Job('j', {
        'tarih': '2024',
        'title': 'Oil and filter',
        'type': 'maintenance',
        'maint': ['m1', 'm2'],
        'note': 'Mobil 1',
        'src': 'migrated',
        'photo': 'x',
      });
      expect(keepMovedJobReasonsFor(j, m), [
        'title changed',
        'linked to other maintenance items',
        'note changed',
        'more details added',
      ]);
    });
  });

  group('ARC-05 / ARC-12 car files', () {
    Future<(FakeFirebaseFirestore, Store, MemFiles)> withFiles() async {
      final files = MemFiles({
        'users/u/cars/m/p1.jpg',
        'users/u/cars/m/p1_t.jpg',
        'users/u/cars/m/docs/d1.pdf', // used by a library copy
        'users/u/cars/p/x.jpg',
      });
      final (db, st) = await boot((db) async {
        await car(db, 'm').collection('photos').doc('p1').set({
          'url': 'https://store/users/u/cars/m/p1.jpg',
          'thumb': 'https://store/users/u/cars/m/p1_t.jpg',
        });
        await col(db, 'library').doc('d1').set({
          'title': 'Shop manual',
          'url': 'https://store/users/u/cars/m/docs/d1.pdf',
          'cars': ['m', 'p'],
          'legacy': 'garage/m/docs/d1',
        });
      });
      return (db, st, files);
    }

    test('confirmed: own files go, shared ones stay, log done', () async {
      final (db, st, files) = await withFiles();
      final r = await st.deleteCar('m', files: files);
      expect(r.records, SyncState.confirmed);
      expect(r.filesKept, isEmpty);
      expect(files.files, {
        'users/u/cars/m/docs/d1.pdf',
        'users/u/cars/p/x.jpg',
      });
      final lib = (await col(db, 'library').doc('d1').get()).data()!;
      expect(lib['cars'], ['p']);
      expect((lib['formerCars'] as List).single['name'], 'Mustang');
      final log = (await col(db, 'migrations').get()).docs.single.data();
      expect(log['kind'], 'car-files');
      expect(log['status'], 'done');
    });

    test(
      'pending, then rejected: no file is removed, error reported',
      () async {
        final (db, st, files) = await withFiles();
        final before = {...files.files};
        final reject = Completer<void>();
        st.commitBatch = (b, _) => reject.future;
        final r = await st.deleteCar('m', files: files);
        expect(r.records, SyncState.pending);
        expect(r.filesKept, contains('not reached the server'));
        expect(files.files, before);
        reject.completeError(Exception('permission-denied'));
        await settleDown();
        expect('${st.error}', contains('permission-denied'));
        expect((await car(db, 'm').get()).exists, isTrue); // never deleted
        expect(files.files, before);
      },
    );

    test(
      'server read fails: files kept; retry from Data checks works',
      () async {
        final (db, st, files) = await withFiles();
        st.serverGet = (q) => Future.error(Exception('unavailable'));
        final r = await st.deleteCar('m', files: files);
        expect(r.records, SyncState.confirmed);
        expect(r.filesKept, contains('Could not ask the server'));
        expect(files.files.length, 4);
        final log = MigrationLog(
          (await col(db, 'migrations').get()).docs.single.id,
          (await col(db, 'migrations').get()).docs.single.data(),
        );
        expect(log.status, 'waiting');
        st.serverGet = (q) => q.get();
        final (n, left, why) = await st.retryCarFiles(log, files: files);
        expect(why, isEmpty);
        expect(n, 2);
        expect(left, isEmpty);
        expect(files.files, {
          'users/u/cars/m/docs/d1.pdf',
          'users/u/cars/p/x.jpg',
        });
        expect(
          (await col(db, 'migrations').doc(log.id).get()).data()!['status'],
          'done',
        );
      },
    );

    test('the car still on the server: nothing removed', () async {
      final (db, st, files) = await withFiles();
      final (n, _, why) = await st.cleanupCarFiles('m', files: files);
      expect(n, 0);
      expect(why, contains('still on the server'));
      expect(files.files.length, 4);
    });

    test(
      'a library file not loaded on this device is still protected',
      () async {
        final (db, st, files) = await withFiles();
        st.library = []; // as if the library listener had failed
        await st.deleteCar('m', files: files);
        expect(files.files, contains('users/u/cars/m/docs/d1.pdf'));
      },
    );
  });

  group('ARC-07 / ARC-13 copies and their undo', () {
    test('spare copy undo keeps a fitted copy and names it', () async {
      final (db, st) = await boot((db) async {
        await col(db, 'parts').doc('s1').set({'name': 'Fuel pump'});
        await col(db, 'parts').doc('s2').set({'name': 'Clutch fork'});
      });
      final (s, clash) = await st.copySpareParts(st.parts);
      expect(s, SyncState.confirmed);
      expect(clash, isEmpty);
      await col(db, 'inventory').doc('s2').update({'state': 'Fitted'});
      await settleDown();
      final log = (await st.migrations()).single;
      expect(log.state, 'done');
      final (_, kept) = await st.undoSpareCopy(log);
      expect(kept.single, startsWith('Clutch fork: changed since the copy'));
      final inv = (await col(db, 'inventory').get()).docs.map((d) => d.id);
      expect(inv, ['s2']);
      expect((await st.migrations()).single.status, 'partly undone (1 kept)');
    });

    test('spare copy undo keeps a copy a build sheet line points at', () async {
      final (db, st) = await boot((db) async {
        await col(db, 'parts').doc('s1').set({'name': 'Fuel pump'});
      });
      await st.copySpareParts(st.parts);
      await car(db, 'p').collection('build').doc('b').set({
        'unit': 'Fuel pump',
        'items': ['s1'],
      });
      await settleDown();
      final (_, kept) = await st.undoSpareCopy((await st.migrations()).single);
      expect(kept.single, contains('linked from a car record'));
    });

    test('a second copy run never overwrites (stale preview)', () async {
      final (db, st) = await boot((db) async {
        await col(db, 'parts').doc('s1').set({'name': 'Fuel pump'});
      });
      final list = st.parts;
      await st.copySpareParts(list);
      await col(db, 'inventory').doc('s1').update({'location': 'Shelf B'});
      final (_, clash) = await st.copySpareParts(list); // same old preview
      expect(clash, ['s1']);
      expect(
        (await col(db, 'inventory').doc('s1').get()).data()!['location'],
        'Shelf B',
      );
    });

    Future<(FakeFirebaseFirestore, Store)> docs() => boot((db) async {
      for (final id in ['d1', 'd2', 'd3']) {
        await car(db, 'p').collection('docs').doc(id).set({
          'kind': 'Manual',
          'title': 'Manual $id',
          'url': 'https://store/users/u/cars/p/docs/$id.pdf',
        });
      }
    });

    test(
      'document copy undo keeps edited, shared and evidence copies',
      () async {
        final (db, st) = await docs();
        final plan = docCopyPlan('p', st.carDocsOf('p'), st.library);
        final (s, clash) = await st.runDocCopy(plan);
        expect(s, SyncState.confirmed);
        expect(clash, isEmpty);
        await col(db, 'library').doc('d1').update({
          'cars': ['p', 'm'],
        });
        await car(db, 'p').update({
          'spec': [
            {
              'key': 'Drive',
              'factory': 'AWD',
              'evidence': ['lib:d2'],
            },
          ],
        });
        await settleDown();
        final log = (await st.migrations()).single;
        final (_, kept) = await st.undoDocCopy(log);
        expect(kept, hasLength(2));
        expect(kept.join(' '), contains('linked to another car'));
        expect(kept.join(' '), contains('used as evidence'));
        final lib = (await col(db, 'library').get()).docs.map((d) => d.id);
        expect(lib.toSet(), {'d1', 'd2'});
      },
    );

    test('a library id created after the preview is not overwritten', () async {
      final (db, st) = await docs();
      final plan = docCopyPlan('p', st.carDocsOf('p'), st.library);
      await col(db, 'library').doc('d3').set({'title': 'Someone else'});
      final (_, clash) = await st.runDocCopy(plan);
      expect(clash, ['d3']);
      expect(
        (await col(db, 'library').doc('d3').get()).data()!['title'],
        'Someone else',
      );
      final log = (await st.migrations()).single;
      expect(log.clashes, ['d3']);
      expect(log.state, 'done');
    });

    test('Remove old keeps a record that differs from its copy', () async {
      final (db, st) = await docs();
      await st.runDocCopy(docCopyPlan('p', st.carDocsOf('p'), st.library));
      await col(db, 'library').doc('d1').update({'title': 'Owner manual'});
      await settleDown();
      final (s, kept) = await st.removeCopiedCarDocs('p');
      expect(s, SyncState.confirmed);
      expect(kept, ['Manual d1']);
      final left = (await car(db, 'p').collection('docs').get()).docs;
      expect(left.map((d) => d.id), ['d1']);
    });
  });

  group('ARC-08 runs over several batches', () {
    Future<(FakeFirebaseFirestore, Store, List<KeyStep>)> many() async {
      final (db, st) = await boot((db) async {
        final b = db.batch();
        for (var i = 0; i < 450; i++) {
          b.set(car(db, 'p').collection('costs').doc('c$i'), {'item': 'x$i'});
        }
        await b.commit();
      });
      final steps = [
        for (var i = 0; i < 450; i++)
          KeyStep('p', XlKind.cost, 'c$i', 'xl:Harcamalar:$i', 'fp$i'),
      ];
      return (db, st, steps);
    }

    test('all batches land: done, on the server record itself', () async {
      final (_, st, steps) = await many();
      expect(await st.runSourceKeys(steps, 0), SyncState.confirmed);
      final log = (await st.migrations()).single;
      expect(log.batches, 2);
      expect(log.ok.toSet(), {0, 1});
      expect(log.state, 'done');
    });

    test('second batch rejected: partial, first batch kept', () async {
      final (db, st, steps) = await many();
      var calls = 0;
      st.commitBatch = (b, i) {
        calls++;
        // call 1 = the log, 2 = batch 0, 3 = batch 1
        return calls == 3 ? Future.error(Exception('rejected')) : b.commit();
      };
      expect(await st.runSourceKeys(steps, 0), SyncState.failed);
      await settleDown();
      final log = (await st.migrations()).single;
      expect(log.state, 'partial');
      expect(log.ok, [0]);
      expect(log.failed, [1]);
      expect(log.canUndo, isTrue);
      final c0 = (await car(db, 'p').collection('costs').doc('c0').get());
      final c449 = (await car(db, 'p').collection('costs').doc('c449').get());
      expect(c0.data()!['srcKey'], 'xl:Harcamalar:0');
      expect(c449.data()!['srcKey'], isNull);
    });

    test(
      'still waiting for the server: pending, also after a restart',
      () async {
        final (db, st, steps) = await many();
        var calls = 0;
        final hang = Completer<void>();
        st.commitBatch = (b, i) => ++calls == 1 ? b.commit() : hang.future;
        expect(await st.runSourceKeys(steps, 0), SyncState.pending);
        // A new session reads the same log from the database.
        final again = Store(uid, db: db);
        final log = (await again.migrations()).single;
        expect(log.state, 'pending');
        expect(log.canUndo, isFalse);
      },
    );

    test('logs written before this fix keep their stored status', () {
      expect(MigrationLog('x', {'status': 'done'}).state, 'done');
      expect(
        MigrationLog('x', {'status': 'running', 'batches': 1}).state,
        'pending',
      );
      expect(
        MigrationLog('x', {
          'batches': 2,
          'failed': [0, 1],
        }).state,
        'failed',
      );
    });
  });

  group('ARC-11 typed links stop deletions', () {
    test('inventory, shelf, Work done and wishes all count, per car', () {
      final links = incomingLinks(
        carIds: ['p', 'm'],
        jobs: {
          'p': [
            {
              'maint': ['m1'],
              'lines': [
                {
                  'costIds': ['c1'],
                },
              ],
            },
          ],
        },
        wishes: {
          'm': [
            {'budget': 'b1', 'job': 'j9'},
          ],
        },
        items: [
          {'costCar': 'm', 'cost': 'c5'},
          {'costCar': 'm', 'cost': 'c5'},
        ],
        shelf: [
          {'costCar': 'p', 'cost': 'c7'},
        ],
      );
      expect(links[refKey(XlKind.maint, 'p', 'm1')], ['a Work done record']);
      expect(links[refKey(XlKind.cost, 'p', 'c1')], ['a Work done line']);
      expect(links[refKey(XlKind.cost, 'm', 'c5')], hasLength(2));
      expect(links[refKey(XlKind.cost, 'p', 'c7')], ['a shelf item']);
      expect(links[refKey(XlKind.budget, 'm', 'b1')], ['planned work']);
      expect(links[refKey(XlKind.job, 'm', 'j9')], ['planned work']);
      // Same id, other car: not linked.
      expect(links[refKey(XlKind.cost, 'p', 'c5')], isNull);
    });

    test('a link made after the preview still stops the delete', () async {
      final (db, st) = await boot((db) async {
        await car(db, 'm').collection('costs').doc('c5').set({
          'item': 'Mega fuse 175A',
          'src': 'xlsx',
        });
      });
      expect(st.linkedFrom('m', XlKind.cost, 'c5'), isEmpty);
      // Preview said deletable; then a part is made from the purchase.
      await col(
        db,
        'inventory',
      ).doc('i1').set({'name': 'Mega fuse', 'costCar': 'm', 'cost': 'c5'});
      await settleDown();
      expect(st.linkedFrom('m', XlKind.cost, 'c5'), ['an inventory part']);
    });
  });

  test(
    'cross-app isolation: car parts never go to the diecast collection',
    () async {
      final (db, st) = await boot((db) async {
        await col(db, 'parts').doc('s1').set({'name': 'Fuel pump'});
        await col(db, 'items').doc('dc1').set({'name': 'Diecast 1:18'});
      });
      await st.copySpareParts(st.parts);
      expect((await col(db, 'inventory').get()).docs.map((d) => d.id), ['s1']);
      final diecast = (await col(db, 'items').get()).docs;
      expect(diecast.map((d) => d.id), ['dc1']);
      expect(diecast.single.data(), {'name': 'Diecast 1:18'});
    },
  );

  test('AUD-18-01 jobTotal uses the car currency rule for linked costs', () {
    const rates = [Rate('2025-01-02', 40, 42)];
    final m = Money(rates.toList(), today: '2025-12-31');
    final c = Cost('c1', {
      'item': 'Pump',
      'tutar': 420.0,
      'pb': 'TL',
      'tarih': '2025-01-02',
    });
    final j = Job('j', {
      'tarih': '2025-01-02',
      'title': 'Pump',
      'lines': [
        {
          'text': 'Pump',
          'costIds': ['c1'],
        },
      ],
    });
    final eur = jobTotal(j, Car('p', {'currency': 'EUR'}), [c], m);
    final usd = jobTotal(j, Car('p', {}), [c], m);
    expect(eur, closeTo(10, 1e-9));
    expect(usd, closeTo(10.5, 1e-9));
  });
}

/// [keepMovedJobReasons] for tick "2024" of [m].
List<String> keepMovedJobReasonsFor(Job j, MaintItem m) =>
    keepMovedJobReasons(j, m, '2024');
