// Track T scenarios (docs/audits/integration-verification-plan.md), run by
// emulator_main.dart against the local Firestore emulator. Two genuinely
// independent clients: device A and device B are separate Firebase apps
// with separate SDK instances and caches, signed in as the same user. No
// listener changes are simulated; where a scenario needs a moment between
// two steps of the app's code, the app's own test hooks run device B's real
// write in that moment. Nothing here talks to a real Firebase project.
import 'dart:async';
import 'dart:typed_data';

import 'package:carprojects/backup.dart';
import 'package:carprojects/backup_files.dart';
import 'package:carprojects/car_files.dart';
import 'package:carprojects/importer.dart';
import 'package:carprojects/integrity.dart';
import 'package:carprojects/knowledge_export.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/packages.dart';
import 'package:carprojects/reimport.dart';
import 'package:carprojects/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:garage_money/garage_money.dart' show Rate;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'browser_folder.dart';

class Env {
  final FirebaseFirestore dbA, dbB;
  final String uid;
  Env(this.dbA, this.dbB, this.uid);

  DocumentReference<Map<String, dynamic>> get root =>
      dbA.collection('users').doc(uid);

  /// A started Store on device A or B.
  Future<Store> device(FirebaseFirestore db) async {
    final st = Store(uid, db: db);
    st.start();
    await settle();
    return st;
  }

  Future<void> settle([int ms = 600]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  /// Waits until [ok] is true (a listener caught up), at most [ms].
  Future<void> until(bool Function() ok, String what, {int ms = 8000}) async {
    final sw = Stopwatch()..start();
    while (!ok()) {
      if (sw.elapsedMilliseconds > ms) throw StateError('timeout: $what');
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  Future<Map<String, dynamic>?> server(String path) async =>
      (await dbA.doc(path).get(const GetOptions(source: Source.server))).data();

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> serverAll(
    String path,
  ) async =>
      (await dbA.collection(path).get(const GetOptions(source: Source.server)))
          .docs;
}

class Scenario {
  final String id, title;
  final Future<List<String>> Function(Env e) run;
  const Scenario(this.id, this.title, this.run);
}

/// Checks that did not hold in the current scenario; the scenario still
/// runs to the end, so its notes are recorded with the failure.
final fails = <String>[];

/// A check that must hold for PASS.
void check(bool ok, String what) {
  if (!ok) fails.add(what);
}

Map<String, dynamic> cost(int no, String item, double tutar) => {
  'id': 'x$no',
  'no': no,
  'item': item,
  'tutar': tutar,
  'pb': 'USD',
  'tarih': '2025-01-0${no % 9 + 1}',
  'type': 'restoration',
  'src': 'xlsx',
};

ImportPlan sheet(List<Map<String, dynamic>> costs) =>
    ImportPlan('copy-of-workbook.xlsx')..costs.addAll(costs);

/// Imports [p] into car [car] on [st] with no choices beyond [ch].
Future<ImportOutcome> importInto(
  Store st,
  String car,
  ImportPlan p, {
  ReimportChoices? ch,
}) => st.applyImport(
  p,
  st.planImport(p, car),
  ch ?? ReimportChoices(),
  carId: car,
  settings: st.settingsPlanFor(p, st.car(car)),
);

/// Storage stand-in that records what the app asked to delete (files are
/// not in the Firestore emulator).
class RecordingFiles implements FileStore {
  final Set<String> files;
  final deleted = <String>[];
  RecordingFiles(this.files);
  @override
  Future<List<String>> listAll(String folder) async => [
    for (final f in files)
      if (f.startsWith('$folder/')) f,
  ];
  @override
  Future<void> delete(String path) async {
    deleted.add(path);
    files.remove(path);
  }

  @override
  String? pathOf(String url) =>
      url.startsWith('https://store/') ? url.substring(14) : null;
}

final scenarios = <Scenario>[
  Scenario('T0', 'harness: both devices read what the other wrote', (e) async {
    final a = await e.device(e.dbA), b = await e.device(e.dbB);
    final id = a.saveDoc(a.carsRef, {'name': 'UAT smoke'});
    await e.until(() => b.car(id) != null, 'device B sees the car');
    return ['car $id written on A, seen by B through the emulator'];
  }),

  // ---------------- BD-03 ----------------
  Scenario('BD03', 'leaveOut set on B survives a later edit on A', (e) async {
    await e.root.collection('garage').doc('p').set({'name': '997'});
    await e.root.collection('garage/p/photos').doc('ph').set({
      'url': 'https://store/users/u/cars/p/ph.jpg',
      'caption': 'Engine bay',
      'items': ['b1'],
      'role': 'Before',
      'tarih': '2025-01-01',
    });
    final a = await e.device(e.dbA), b = await e.device(e.dbB);
    await e.until(() => a.photosOf('p').isNotEmpty, 'A sees the photo');
    await e.until(() => b.photosOf('p').isNotEmpty, 'B sees the photo');
    check(!a.photosOf('p').single.leaveOut, 'A starts with leaveOut off');
    // B switches it on; A, still holding its older copy, edits the caption.
    b.updatePhoto('p', 'ph', {'leaveOut': true});
    await e.dbB.waitForPendingWrites();
    a.updatePhoto('p', 'ph', {'caption': 'Engine'});
    await e.dbA.waitForPendingWrites();
    var d = (await e.server('users/${e.uid}/garage/p/photos/ph'))!;
    check(d['leaveOut'] == true, 'B\'s choice kept');
    check(d['caption'] == 'Engine', 'A\'s caption saved');
    check('${d['items']}' == '[b1]', 'tags kept');
    // Reverse: B switches it off; A tags a part.
    b.updatePhoto('p', 'ph', {'leaveOut': FieldValue.delete()});
    await e.dbB.waitForPendingWrites();
    a.updatePhoto('p', 'ph', {
      'items': ['b1', 'b2'],
    });
    await e.dbA.waitForPendingWrites();
    d = (await e.server('users/${e.uid}/garage/p/photos/ph'))!;
    check(!d.containsKey('leaveOut'), 'B\'s switch-off kept');
    check('${d['items']}' == '[b1, b2]', 'A\'s tags saved');
    return [
      'on: leaveOut=true kept after A\'s caption edit',
      'off: no leaveOut after A\'s tag edit',
    ];
  }),

  // ---------------- BA-V4 / BB-V3 ----------------
  Scenario(
    'BAV4',
    'link made on B after A\'s server check, before A deletes the row',
    (e) async {
      await e.root.collection('garage').doc('m').set({'name': 'Mustang'});
      final a = await e.device(e.dbA), b = await e.device(e.dbB);
      await e.until(() => a.car('m') != null, 'A sees the car');
      final first = await importInto(
        a,
        'm',
        sheet([cost(5, 'Mega fuse 175A', 10.53), cost(6, 'Relay', 4)]),
      );
      check(first.state == SyncState.confirmed, 'first import confirmed');
      await e.until(() => a.costsOf('m').length == 2, 'A has both costs');
      final fuse = a.costsOf('m').firstWhere((c) => c.no == 5).id;
      // The workbook no longer has row 5; the owner ticks its deletion.
      final p2 = sheet([cost(6, 'Relay', 4)]);
      final ch = ReimportChoices()..delete.add(fuse);
      // B writes through its own SDK instance:
      a.beforeImportWrite = () async {
        await e.dbB
            .collection('users')
            .doc(e.uid)
            .collection('inventory')
            .doc('i1')
            .set({
              'name': 'Mega fuse 175A',
              'costCar': 'm',
              'cost': fuse,
              'state': 'Spare',
            });
        await e.dbB.waitForPendingWrites();
      };
      final out = await importInto(a, 'm', p2, ch: ch);
      a.beforeImportWrite = null;
      final costDoc = await e.server('users/${e.uid}/garage/m/costs/$fuse');
      final item = await e.server('users/${e.uid}/inventory/i1');
      check(item != null, 'B\'s part exists');
      final notes = [
        'import run: ${out.run.name}, deleted ${out.removed}, '
            'skipped: ${out.skipped.join(' / ')}',
        'purchase $fuse after the import: '
            '${costDoc == null ? 'DELETED' : 'kept'}',
        'inventory part i1 points at cost $fuse: ${item!['cost'] == fuse}',
      ];
      check(costDoc != null, 'the linked purchase must not be deleted');
      b.dispose();
      return notes;
    },
  ),

  // ---------------- BB-V2 ----------------
  Scenario(
    'BBV2',
    'same new row imported on B between A\'s server check and A\'s write',
    (e) async {
      await e.root.collection('garage').doc('m').set({'name': 'Mustang'});
      final a = await e.device(e.dbA), b = await e.device(e.dbB);
      await e.until(() => a.car('m') != null && b.car('m') != null, 'cars');
      final p = sheet([cost(9, 'Ignition coil', 40)]);
      ImportOutcome? onB;
      a.beforeImportWrite = () async {
        onB = await importInto(b, 'm', p);
        await e.dbB.waitForPendingWrites();
      };
      final onA = await importInto(a, 'm', p);
      a.beforeImportWrite = null;
      final all = await e.serverAll('users/${e.uid}/garage/m/costs');
      final rows = all
          .where((d) => d.data()['srcKey'] == 'Harcamalar/No 9')
          .toList();
      final notes = [
        'all cost records: ${[for (final d in all) '${d.id} ${d.data()['srcKey']} ${d.data()['item']}']}',
        'B: ${onB?.run.name}, written ${onB?.written}',
        'A: ${onA.run.name}, written ${onA.written}, '
            'skipped: ${onA.skipped.join(' / ')}',
        'records with source key Harcamalar/No 9 on the server: '
            '${rows.length}',
      ];
      check(rows.length == 1, 'the row must exist once, not ${rows.length}');
      return notes;
    },
  ),

  Scenario('BBV2x5', 'BB-V2 race repeated on 5 fresh cars', (e) async {
    final a = await e.device(e.dbA), b = await e.device(e.dbB);
    final counts = <int>[];
    for (var i = 0; i < 5; i++) {
      final car = 'r$i';
      await e.root.collection('garage').doc(car).set({'name': 'Race $i'});
      await e.until(() => a.car(car) != null && b.car(car) != null, 'cars');
      final p = sheet([cost(9, 'Ignition coil', 40)]);
      a.beforeImportWrite = () async {
        await importInto(b, car, p);
        await e.dbB.waitForPendingWrites();
      };
      await importInto(a, car, p);
      a.beforeImportWrite = null;
      counts.add(
        (await e.serverAll('users/${e.uid}/garage/$car/costs'))
            .where((d) => d.data()['srcKey'] == 'Harcamalar/No 9')
            .length,
      );
    }
    check(counts.every((n) => n == 1), 'one record per run, got $counts');
    b.dispose();
    return ['records per run: $counts'];
  }),

  // ---------------- BB-V1 (BB-01, BB-04 on real transactions) ----------
  Scenario(
    'BBV1',
    'changes on B after A\'s preview / after A\'s server check are kept',
    (e) async {
      await e.root.collection('garage').doc('p').set({
        'name': '997',
        'faiz': .35,
        'xlSettings': {'faiz': .35},
      });
      final a = await e.device(e.dbA), b = await e.device(e.dbB);
      await e.until(() => a.car('p') != null, 'A sees the car');
      await importInto(a, 'p', sheet([cost(1, 'Pump', 100)]));
      await e.until(() => a.costsOf('p').length == 1, 'A sees the cost');
      await e.until(() => b.costsOf('p').isNotEmpty, 'B sees the cost');
      final pumpId = a.costsOf('p').single.id;
      // A previews a workbook that changes interest and the pump's amount.
      final p = sheet([cost(1, 'Pump', 120)])..faiz = .42;
      final plan = a.planImport(p, 'p');
      final settings = a.settingsPlanFor(p, a.car('p'));
      final ch = ReimportChoices()..fields['car/faiz'] = true;
      for (final r in plan.rows) {
        for (final f in r.diffs) {
          ch.fields[fieldKey(r, f.field)] = true;
        }
      }
      // B changes interest after the preview (BB-01) ...
      await e.dbB.doc('users/${e.uid}/garage/p').update({'faiz': .30});
      await e.dbB.waitForPendingWrites();
      // ... and the pump's note after A's server check (BB-04).
      a.beforeImportWrite = () async {
        await e.dbB.doc('users/${e.uid}/garage/p/costs/$pumpId').update({
          'note': 'paid by card',
        });
        await e.dbB.waitForPendingWrites();
      };
      final out = await a.applyImport(
        p,
        plan,
        ch,
        carId: 'p',
        settings: settings,
      );
      a.beforeImportWrite = null;
      final car = (await e.server('users/${e.uid}/garage/p'))!;
      final pump = (await e.server('users/${e.uid}/garage/p/costs/$pumpId'))!;
      final notes = [
        'run ${out.run.name}; skipped: ${out.skipped.join(' / ')}',
        'interest on the server: ${car['faiz']} (B set 0.30)',
        'pump: note "${pump['note']}", amount ${pump['tutar']}',
      ];
      check(car['faiz'] == .30, 'B\'s interest kept');
      check(pump['note'] == 'paid by card', 'B\'s note kept');
      check(pump['tutar'] == 100, 'stale row not written');
      b.dispose();
      return notes;
    },
  ),

  // ---------------- BB-V5 ----------------
  Scenario('BBV5', 'transaction settles after the screen gave up', (e) async {
    await e.root.collection('garage').doc('p').set({'name': '997'});
    final a = await e.device(e.dbA);
    await e.until(() => a.car('p') != null, 'A sees the car');
    a.syncWait = const Duration(milliseconds: 150);
    // The record transaction answers only after 2.5 s.
    a.onImportTx = (n) async {
      if (n == 0) await Future<void>.delayed(const Duration(seconds: 2));
    };
    final p = sheet([cost(1, 'Pump', 100), cost(2, 'Hose', 10)]);
    final out = await importInto(a, 'p', p);
    a.onImportTx = null;
    final said = out.skipped.join(' / ');
    check(out.run != ImportRun.failed, 'not reported as failed');
    check(
      !said.contains('Nothing was imported') && !said.contains('not written'),
      'no definitive "nothing imported"',
    );
    await e.settle(3500); // the late commit lands
    final rows = await e.serverAll('users/${e.uid}/garage/p/costs');
    check(rows.length == 2, 'both records saved once (${rows.length})');
    // "Restart": a new client (device B) opens the app and previews again.
    final b = await e.device(e.dbB);
    await e.until(() => b.costsOf('p').length == 2, 'B sees both');
    final again = b.planImport(p, 'p');
    final adds = again.withStatus(RowStatus.added).length;
    check(adds == 0, 'a second preview adds nothing ($adds)');
    final out2 = await importInto(b, 'p', p);
    final rows2 = await e.serverAll('users/${e.uid}/garage/p/costs');
    check(rows2.length == 2, 'no duplicate after re-import (${rows2.length})');
    b.dispose();
    return [
      'screen: run ${out.run.name}, state ${out.state.name}: $said',
      'notice after settling: ${a.notice ?? '(none)'}',
      'server after settling: ${rows.length} records',
      'after restart, second import: ${out2.run.name}, '
          'written ${out2.written}; records ${rows2.length}',
    ];
  }),

  Scenario('BBV5car', 'car part settles late: records not sent, notice', (
    e,
  ) async {
    await e.root.collection('garage').doc('p').set({
      'name': '997',
      'faiz': .35,
      'xlSettings': {'faiz': .35},
    });
    final a = await e.device(e.dbA);
    await e.until(() => a.car('p') != null, 'A sees the car');
    a.syncWait = const Duration(milliseconds: 100);
    a.onImportTx = (n) async {
      if (n == -1) await Future<void>.delayed(const Duration(seconds: 2));
    };
    final p = sheet([cost(1, 'Pump', 100)])..faiz = .42;
    final out = await a.applyImport(
      p,
      a.planImport(p, 'p'),
      ReimportChoices()..fields['car/faiz'] = true,
      carId: 'p',
      settings: a.settingsPlanFor(p, a.car('p')),
    );
    a.onImportTx = null;
    check(out.run == ImportRun.pending, 'pending (${out.run.name})');
    await e.settle(3500);
    final car = (await e.server('users/${e.uid}/garage/p'))!;
    final rows = await e.serverAll('users/${e.uid}/garage/p/costs');
    check(car['faiz'] == .42, 'car settings saved late');
    check(rows.isEmpty, 'records were not sent');
    check((a.notice ?? '').contains('run the import again'), 'notice given');
    final out2 = await importInto(a, 'p', p);
    final rows2 = await e.serverAll('users/${e.uid}/garage/p/costs');
    check(rows2.length == 1, 'records once after running it again');
    return [
      'screen: ${out.skipped.join(' / ')}',
      'notice: ${a.notice}',
      'second run: ${out2.run.name}, records ${rows2.length}',
    ];
  }),

  // ---------------- BA-V3 ----------------
  Scenario('BAV3del', 'car deletion interrupted after batch 1, then rerun', (
    e,
  ) async {
    await e.root.collection('garage').doc('x').set({'name': 'UAT 997'});
    final w = e.dbA.batch();
    for (var i = 0; i < 450; i++) {
      w.set(e.root.collection('garage/x/costs').doc('c$i'), {
        'item': 'Part $i',
        'tutar': 1,
        'pb': 'USD',
        'tarih': '2025-01-01',
      });
    }
    await w.commit();
    final a = await e.device(e.dbA);
    await e.until(() => a.costsOf('x').length == 450, 'A sees 450 costs');
    a.commitBatch = (b, i) =>
        i == 1 ? Future.error(StateError('connection lost')) : b.commit();
    final files = RecordingFiles({'users/${e.uid}/cars/x/a.jpg'});
    final first = await a.deleteCar('x', files: files);
    final filesAfterFirst = files.deleted.length;
    a.commitBatch = (b, _) => b.commit();
    final left = await e.serverAll('users/${e.uid}/garage/x/costs');
    final carLeft = await e.server('users/${e.uid}/garage/x');
    final logs1 = await e.serverAll('users/${e.uid}/migrations');
    // Restart on device B and delete again.
    final b = await e.device(e.dbB);
    await e.until(() => b.car('x') != null || carLeft == null, 'B loads');
    final second = carLeft == null
        ? null
        : await b.deleteCar('x', files: files);
    final left2 = await e.serverAll('users/${e.uid}/garage/x/costs');
    final car2 = await e.server('users/${e.uid}/garage/x');
    check(left2.isEmpty && car2 == null, 'rerun removes everything');
    b.dispose();
    return [
      'first run: ${first.records.name}; on the server: car '
          '${carLeft == null ? 'gone' : 'still there'}, ${left.length} '
          'costs left, ${logs1.length} log(s); files deleted '
          '$filesAfterFirst; error shown: ${first.error}',
      'rerun on B: ${second?.records.name ?? 'not needed'}; costs left '
          '${left2.length}, car ${car2 == null ? 'gone' : 'there'}; files '
          'deleted ${files.deleted.length}',
    ];
  }),

  Scenario('BAV3off', 'car deleted while offline keeps files until online', (
    e,
  ) async {
    await e.root.collection('garage').doc('x').set({
      'name': 'UAT 997',
      'photo': 'https://store/users/${e.uid}/cars/x/a.jpg',
    });
    await e.root.collection('garage/x/costs').doc('c1').set({
      'item': 'Pump',
      'tutar': 1,
      'pb': 'USD',
      'tarih': '2025-01-01',
    });
    final a = await e.device(e.dbA);
    await e.until(() => a.costsOf('x').length == 1, 'A loads');
    a.syncWait = const Duration(seconds: 1);
    final files = RecordingFiles({'users/${e.uid}/cars/x/a.jpg'});
    await e.dbA.disableNetwork();
    final r = await a.deleteCar('x', files: files);
    final offlineDeleted = files.deleted.length;
    await e.dbA.enableNetwork();
    await e.dbA.waitForPendingWrites();
    await e.settle();
    final car = await e.server('users/${e.uid}/garage/x');
    final logs = await a.migrations();
    final log = logs.where((l) => l.kind == 'car-files').firstOrNull;
    check(r.records != SyncState.failed, 'deletion queued (${r.records.name})');
    check(offlineDeleted == 0, 'no file removed while offline');
    check(car == null, 'car gone after reconnecting');
    check(log != null, 'files log kept for a retry');
    final (n, left, why) = log == null
        ? (0, const <String>[], 'no log')
        : await a.retryCarFiles(log, files: files);
    check(
      files.deleted.contains('users/${e.uid}/cars/x/a.jpg'),
      'retry removes the car file',
    );
    return [
      'offline: records ${r.records.name}; files removed $offlineDeleted; '
          'message: ${r.filesKept}',
      'online: car ${car == null ? 'gone' : 'there'}; log '
          '${log?.state ?? '-'}; retry removed $n, left $left $why',
    ];
  }),

  Scenario('BBV4off', 'import pressed while offline changes nothing', (
    e,
  ) async {
    await e.root.collection('garage').doc('m').set({'name': 'Mustang'});
    final a = await e.device(e.dbA);
    await e.until(() => a.car('m') != null, 'A loads');
    await e.dbA.disableNetwork();
    final out = await importInto(a, 'm', sheet([cost(1, 'Pump', 100)]));
    await e.dbA.enableNetwork();
    await e.dbA.waitForPendingWrites();
    await e.settle();
    final costs = await e.serverAll('users/${e.uid}/garage/m/costs');
    check(out.state == SyncState.failed, 'reported as not imported');
    check(costs.isEmpty, 'nothing written later either');
    return [
      'offline: ${out.state.name}; ${out.skipped.join(' / ')}',
      'after reconnecting: ${costs.length} cost record(s) on the server',
    ];
  }),

  Scenario('BAV3upd', 'logged update interrupted after batch 1', (e) async {
    final w = e.dbA.batch();
    await e.root.collection('garage').doc('p').set({'name': '997'});
    for (var i = 0; i < 450; i++) {
      w.set(e.root.collection('garage/p/costs').doc('c$i'), {
        'no': i + 1,
        'item': 'Part $i',
        'tutar': 1,
        'pb': 'USD',
        'tarih': '2025-01-01',
        'src': 'xlsx',
      });
    }
    await w.commit();
    final a = await e.device(e.dbA);
    await e.until(() => a.costsOf('p').length == 450, 'A sees 450 costs');
    final steps = previewSourceKeys(a).steps;
    a.commitBatch = (b, i) =>
        i == 1 ? Future.error(StateError('connection lost')) : b.commit();
    final s = await a.runSourceKeys(steps, 0);
    a.commitBatch = (b, _) => b.commit();
    await e.settle();
    final logs = await a.migrations();
    final log = logs.firstWhere((l) => l.kind == 'source-keys');
    final keyed = (await e.serverAll('users/${e.uid}/garage/p/costs'))
        .where((d) => d.data()['srcKey'] != null)
        .length;
    check(log.state != 'done', 'not reported done (${log.state})');
    // Restart on B: undo what landed.
    final b = await e.device(e.dbB);
    await e.until(() => b.costsOf('p').length == 450, 'B loads');
    final bl = (await b.migrations()).firstWhere((l) => l.id == log.id);
    final u = await b.undoSourceKeys(bl);
    await e.settle();
    final keyed2 = (await e.serverAll('users/${e.uid}/garage/p/costs'))
        .where((d) => d.data()['srcKey'] != null)
        .length;
    b.dispose();
    return [
      'run: ${s.name}; log state "${log.state}" ok=${log.ok} '
          'failed=${log.failed}; records keyed on the server: $keyed of 450',
      'undo on B: ${u.name}; records still keyed: $keyed2',
    ];
  }),

  // Interrupted document/spare copy is not reproduced here: each copy
  // chunk is its own transaction, run concurrently, and v0.22.1 has no test
  // hook to fail one of them (adding one would change lib/, frozen). The
  // unit test batch_a_test.dart covers it on fake_cloud_firestore.

  // ---------------- BA-V1 (ARC-03, ARC-04 with a second device) --------
  Scenario('BAV1combine', 'combine undo after the survivor was edited on B', (
    e,
  ) async {
    await e.root.collection('garage').doc('p').set({'name': '997'});
    await e.root.collection('garage/p/wish').doc('k').set({
      'title': 'Replace AOS',
      'note': 'Kayser AOS',
      'must': true,
      'status': 'Open',
    });
    await e.root.collection('garage/p/wish').doc('d').set({
      'title': 'AOS Yenileme',
      'note': 'Budget 2027',
      'budget': 'b7',
      'status': 'Open',
    });
    final a = await e.device(e.dbA), b = await e.device(e.dbB);
    await e.until(() => a.wishOf('p').length == 2, 'A sees the wishes');
    WishItem w(Store st, String id) =>
        st.wishOf('p').firstWhere((x) => x.id == id);
    await a.combineWishes('p', w(a, 'k'), w(a, 'd'), title: 'Replace AOS');
    await e.dbA.waitForPendingWrites();
    await e.until(() => w(b, 'd').merged, 'B sees the combine');
    // B edits the survivor's note; A plans the undo from what it sees.
    await e.dbB.doc('users/${e.uid}/garage/p/wish/k').update({
      'note': 'Kayser AOS, ordered',
    });
    await e.dbB.waitForPendingWrites();
    await e.until(
      () => w(a, 'k').note == 'Kayser AOS, ordered',
      'A sees B\'s edit',
    );
    final plan = undoCombinePlan(w(a, 'd'), w(a, 'k'));
    final (st1, msg) = await a.undoCombine('p', plan);
    final k = (await e.server('users/${e.uid}/garage/p/wish/k'))!;
    final d = (await e.server('users/${e.uid}/garage/p/wish/d'))!;
    check(k['note'] == 'Kayser AOS, ordered', 'B\'s note kept');
    check(d['status'] != 'Merged', 'dropped item back');
    // Plan made, then B edits again before A applies: refused.
    await a.combineWishes('p', w(a, 'k'), w(a, 'd'), title: 'Replace AOS');
    await e.dbA.waitForPendingWrites();
    await e.until(() => w(a, 'd').merged, 'combined again');
    final plan2 = undoCombinePlan(w(a, 'd'), w(a, 'k'));
    await e.dbB.doc('users/${e.uid}/garage/p/wish/k').update({
      'note': 'changed between plan and undo',
    });
    await e.dbB.waitForPendingWrites();
    final (st2, msg2) = await a.undoCombine('p', plan2);
    final k2 = (await e.server('users/${e.uid}/garage/p/wish/k'))!;
    check(k2['note'] == 'changed between plan and undo', 'B\'s late edit kept');
    check(st2 != SyncState.confirmed || msg2.isNotEmpty, 'undo refused');
    b.dispose();
    return [
      'undo after B\'s edit: ${st1.name} "$msg"; note "${k['note']}"',
      'undo with an edit between plan and apply: ${st2.name} "$msg2"; '
          'note "${k2['note']}"',
    ];
  }),

  Scenario(
    'BAV1maint',
    'maintenance undo while B added km (A online, offline)',
    (e) async {
      await e.root.collection('garage').doc('p').set({'name': '997'});
      await e.root.collection('garage/p/maint').doc('m1').set({
        'item': 'Brake fluid',
        'done': ['2024|95000', '2023|90000'],
        'ord': 1,
      });
      final a = await e.device(e.dbA), b = await e.device(e.dbB);
      await e.until(() => a.maintOf('p').isNotEmpty, 'A sees the item');
      final notes = <String>[];
      for (final (entry, offline) in [
        ('2024|95000', false),
        ('2023|90000', true),
      ]) {
        await a.moveDone('p', a.maintOf('p').single, entry);
        await e.dbA.waitForPendingWrites();
        await e.until(
          () => a.maintOf('p').single.doneMoved.any((x) => x.startsWith(entry)),
          'moved',
        );
        final x = a
            .maintOf('p')
            .single
            .doneMoved
            .firstWhere((x) => x.startsWith(entry));
        final jobId = x.split('→').last;
        await e.until(() => b.jobsOf('p').any((j) => j.id == jobId), 'B sees');
        if (offline) await e.dbA.disableNetwork();
        await e.dbB.doc('users/${e.uid}/garage/p/jobs/$jobId').update({
          'km': 95123,
        });
        await e.dbB.waitForPendingWrites();
        if (!offline) {
          await e.until(
            () => a.jobsOf('p').firstWhere((j) => j.id == jobId).km == 95123,
            'A sees the km',
          );
        }
        final undo = a.undoMoveDone('p', a.maintOf('p').single, x);
        if (offline) {
          await e.settle(300);
          await e.dbA.enableNetwork();
        }
        final (us, why) = await undo;
        await e.dbA.waitForPendingWrites();
        await e.settle(800);
        final job = await e.server('users/${e.uid}/garage/p/jobs/$jobId');
        check(
          job != null,
          '${offline ? 'offline' : 'online'}: enriched job kept',
        );
        notes.add(
          '${offline ? 'A offline' : 'A online'}: undo ${us.name} $why; job '
          '${job == null ? 'DELETED' : 'kept, km ${job['km']}'}',
        );
      }
      b.dispose();
      return notes;
    },
  ),

  // ---------------- BA-V2 ----------------
  Scenario('BAV2', 'undo of an older copy run without snapshots', (e) async {
    await e.root.collection('garage').doc('p').set({'name': '997'});
    await e.root.collection('garage').doc('m').set({'name': 'Mustang'});
    for (final id in ['d1', 'd2', 'd3', 'd4']) {
      await e.root.collection('garage/p/docs').doc(id).set({
        'kind': 'Manual',
        'title': 'Manual $id',
        'url': 'https://store/users/u/cars/p/docs/$id.pdf',
      });
    }
    final a = await e.device(e.dbA), b = await e.device(e.dbB);
    await e.until(() => a.carDocsOf('p').length == 4, 'A sees the docs');
    final (s0, _) = await a.runDocCopy(
      docCopyPlan('p', a.carDocsOf('p'), a.library),
    );
    await e.dbA.waitForPendingWrites();
    final logId = (await e.serverAll('users/${e.uid}/migrations'))
        .firstWhere((d) => d.data()['kind'] == 'docs-to-library')
        .id;
    // Make it an older-format log: no per-record snapshot.
    await e.dbB.doc('users/${e.uid}/migrations/$logId').update({
      'snap': FieldValue.delete(),
    });
    // On B: d1 linked to a second car; d2's old car record edited; d4
    // used as evidence while A is offline.
    await e.dbB.doc('users/${e.uid}/library/d1').update({
      'cars': ['p', 'm'],
    });
    await e.dbB.doc('users/${e.uid}/garage/p/docs/d2').update({
      'title': 'Owner manual (edited)',
    });
    await e.dbB.waitForPendingWrites();
    await e.until(
      () => a.library.firstWhere((l) => l.id == 'd1').cars.length == 2,
      'A sees B\'s edits',
    );
    // A must hold the old-format log (no snapshot) before going offline.
    var log = (await a.migrations()).firstWhere((l) => l.id == logId);
    for (var i = 0; i < 40 && log.snap.isNotEmpty; i++) {
      await e.settle(250);
      log = (await a.migrations()).firstWhere((l) => l.id == logId);
    }
    check(log.snap.isEmpty, 'A reads the log without snapshots');
    await e.until(
      () => a.carDocsOf('p').any((d) => d.title == 'Owner manual (edited)'),
      'A sees the edited old record',
    );
    await e.settle(500);
    await e.dbA.disableNetwork();
    await e.dbB.doc('users/${e.uid}/garage/p').update({
      'spec': [
        {
          'key': 'Drive',
          'factory': 'AWD',
          'evidence': ['lib:d4'],
        },
      ],
    });
    await e.dbB.waitForPendingWrites();
    // v0.22.2 (IV-05): an undo started offline is refused as a whole.
    final undo = a.undoDocCopy(log);
    await e.settle(300);
    await e.dbA.enableNetwork();
    final (off, offWhy) = await undo;
    await e.dbA.waitForPendingWrites();
    await e.settle(800);
    final libOff = {
      for (final d in await e.serverAll('users/${e.uid}/library')) d.id,
    };
    check(off.name == 'failed', 'offline undo refused (${off.name})');
    check(libOff.length == 4, 'offline undo changed nothing: $libOff');
    // Online, it runs with every check on the server.
    log = (await a.migrations()).firstWhere((l) => l.id == logId);
    final (us, kept) = await a.undoDocCopy(log);
    await e.dbA.waitForPendingWrites();
    await e.settle(800);
    final lib = {
      for (final d in await e.serverAll('users/${e.uid}/library')) d.id,
    };
    check(lib.contains('d1'), 'd1 (two cars) kept');
    check(lib.contains('d2'), 'd2 (old record edited) kept');
    check(!lib.contains('d3'), 'd3 (untouched) removed');
    check(lib.contains('d4'), 'd4 (evidence, set while A was offline) kept');
    b.dispose();
    return [
      'copy ${s0.name}; snapshot removed from the log to make it old-format',
      'undo started offline: ${off.name}: ${offWhy.join(' / ')}',
      'library after the offline try: ${libOff.toList()..sort()}',
      'undo online: ${us.name}; kept: ${kept.join(' / ')}',
      'library after: ${lib.toList()..sort()}',
    ];
  }),

  // ---------------- BA-V5 ----------------
  Scenario('BAV5', 'car app session leaves diecast data untouched', (e) async {
    // A diecast-shaped dataset, as the diecast app stores it.
    final diecast = <String, Map<String, dynamic>>{
      'items/dc1': {'name': 'Porsche 911 1:18', 'pb': 'EUR', 'note': 'mint'},
      'items/dc2': {'name': 'Ford Mustang 1:43', 'tutar': 30},
      'wish/w1': {'name': 'Mustang II 1:18'},
      'meta/settings': {'currency': 'USD'},
      'meta/deposit': {'rate': .4},
      'meta/cats': {
        'list': ['1:18', '1:43'],
      },
      'meta/photoUrls': {'dc1': 'https://store/users/${e.uid}/images/dc1.jpg'},
      'meta/kur': {
        'rows': [
          {'tarih': '2025-01-02', 'usd': 35.1, 'eur': 36.4},
        ],
      },
    };
    for (final MapEntry(:key, :value) in diecast.entries) {
      await e.root
          .collection(key.split('/')[0])
          .doc(key.split('/')[1])
          .set(value);
    }
    await e.root.collection('parts').doc('s1').set({'name': 'Fuel pump'});
    await e.root.collection('garage').doc('x').set({'name': 'UAT 997'});
    await e.root.collection('garage/x/docs').doc('dx').set({
      'kind': 'Manual',
      'title': 'Manual',
      'url': 'https://store/users/${e.uid}/cars/x/docs/dx.pdf',
    });
    final a = await e.device(e.dbA);
    await e.until(() => a.car('x') != null, 'A loads');
    // A car-app session: import, spare copy, doc copy, delete the car.
    await importInto(a, 'x', sheet([cost(1, 'Pump', 100)]));
    await a.copySpareParts(a.parts);
    await e.until(() => a.carDocsOf('x').isNotEmpty, 'docs');
    await a.runDocCopy(docCopyPlan('x', a.carDocsOf('x'), a.library));
    await e.dbA.waitForPendingWrites();
    final files = RecordingFiles({
      'users/${e.uid}/images/dc1.jpg',
      'users/${e.uid}/images/dc1_t.jpg',
      'users/${e.uid}/cars/x/docs/dx.pdf',
      'users/${e.uid}/cars/x/a.jpg',
    });
    await a.deleteCar('x', files: files);
    await e.dbA.waitForPendingWrites();
    await e.settle(800);
    final changed = <String>[];
    for (final MapEntry(:key, :value) in diecast.entries) {
      final now = await e.server('users/${e.uid}/$key');
      if ('$now' != '$value') changed.add(key);
    }
    final roots = <String>{};
    for (final c in [
      'items',
      'wish',
      'meta',
      'garage',
      'inventory',
      'library',
      'shelf',
      'parts',
      'gcosts',
      'migrations',
    ]) {
      if ((await e.serverAll('users/${e.uid}/$c')).isNotEmpty) roots.add(c);
    }
    check(changed.isEmpty, 'diecast documents unchanged: $changed');
    check(
      !files.deleted.any((f) => f.contains('/images/')),
      'no diecast image deleted',
    );
    check(
      files.deleted.contains('users/${e.uid}/cars/x/a.jpg'),
      'the car\'s own unused file deleted',
    );
    check(
      !files.deleted.contains('users/${e.uid}/cars/x/docs/dx.pdf'),
      'the car file the library still uses kept',
    );
    return [
      'diecast documents changed: ${changed.isEmpty ? 'none' : changed}',
      'files the car deletion removed: ${files.deleted}',
      'collections with data afterwards: ${roots.toList()..sort()}',
    ];
  }),
  // ---------------- v0.22.2: protected deletion on two devices ----------
  Scenario('V22live', 'link refused while a deletion holds its mark', (
    e,
  ) async {
    await e.root.collection('garage').doc('p').set({'name': '997'});
    await e.root.collection('garage/p/budget').doc('b1').set({
      'item': 'Paint',
      'tutar': 100,
    });
    final a = await e.device(e.dbA), b = await e.device(e.dbB);
    await e.until(() => b.budgetOf('p').isNotEmpty, 'B sees the line');
    // A's deletion pauses after marking, while it reads the links; B tries
    // to link a payment to the line in that moment.
    LinkSave? bTry;
    a.serverGet = (q) async {
      bTry ??= await b.saveCostChecked('p', {
        'item': 'Deposit',
        'tutar': 50,
        'pb': 'USD',
        'tarih': '2026-12-07',
        'budget': 'b1',
      });
      return q.get(const GetOptions(source: Source.server));
    };
    final r = await a.protectedDelete(
      [
        DelTarget(
          ref: a.budgetRef('p').doc('b1'),
          key: refKey(XlKind.budget, 'p', 'b1'),
          label: 'Paint',
          keep: (_) => const [],
        ),
      ],
      of: 'scenario',
      what: 'Deleting',
    );
    await e.settle(500);
    final costs = await e.serverAll('users/${e.uid}/garage/p/costs');
    final line = await e.server('users/${e.uid}/garage/p/budget/b1');
    check(bTry != null && !bTry!.ok, 'B\'s link refused');
    check(costs.isEmpty, 'nothing half-saved on B');
    check(r.deleted.length == 1 && line == null, 'A deleted the free line');
    b.dispose();
    return [
      'B: ${bTry?.ok == true ? 'saved' : 'refused: ${bTry?.message}'}',
      'A: ${r.state.name}: ${r.message}',
    ];
  }),

  Scenario('V22expire', 'slow run: marks expire, B links, Finish keeps it', (
    e,
  ) async {
    await e.root.collection('garage').doc('p').set({'name': '997'});
    await e.root.collection('garage/p/budget').doc('b1').set({
      'item': 'Paint',
      'tutar': 100,
    });
    final a = await e.device(e.dbA), b = await e.device(e.dbB);
    a.protectTtl = const Duration(seconds: 2);
    b.protectTtl = const Duration(seconds: 2);
    await e.until(() => b.budgetOf('p').isNotEmpty, 'B sees the line');
    // A's link read takes longer than the protection lasts.
    a.serverGet = (q) async {
      await Future<void>.delayed(const Duration(seconds: 3));
      return q.get(const GetOptions(source: Source.server));
    };
    final first = await a.protectedDelete(
      [
        DelTarget(
          ref: a.budgetRef('p').doc('b1'),
          key: refKey(XlKind.budget, 'p', 'b1'),
          label: 'Paint',
          keep: (_) => const [],
        ),
      ],
      of: 'scenario',
      what: 'Deleting',
    );
    a.serverGet = (q) => q.get(const GetOptions(source: Source.server));
    // After expiry and before anyone resumes: B links a payment.
    final l = await b.saveCostChecked('p', {
      'item': 'Deposit',
      'tutar': 50,
      'pb': 'USD',
      'tarih': '2026-12-07',
      'budget': 'b1',
    });
    await e.settle(500);
    final log = (await a.migrations()).firstWhere((m) => m.id == first.run);
    final interrupted = a.isInterrupted(log);
    final fin = await a.finishProtected(log);
    // A second Finish of the same run must not start a competing run.
    final again = await b.finishProtected(log);
    await e.settle(500);
    final line = await e.server('users/${e.uid}/garage/p/budget/b1');
    final old = await e.server('users/${e.uid}/migrations/${first.run}');
    check(first.deleted.isEmpty, 'nothing deleted after expiry');
    check(interrupted, 'shown as interrupted in Data checks');
    check(l.ok, 'B could link after expiry');
    check(line != null && line['deleting'] == null, 'line kept, unmarked');
    check(fin.deleted.isEmpty, 'Finish re-checked and kept the line');
    check(old?['status'] == 'superseded', 'old run superseded');
    check(
      again.deleted.isEmpty && again.state.name == 'failed',
      'second Finish refused',
    );
    b.dispose();
    return [
      'first run: ${first.state.name}: ${first.message}',
      'B link after expiry: ${l.ok ? 'saved' : l.message}',
      'Finish: ${fin.state.name}: ${fin.message}',
      'second Finish: ${again.state.name}: ${again.message}',
    ];
  }),

  Scenario('V22cancel', 'interrupted run cancelled on the other device', (
    e,
  ) async {
    await e.root.collection('garage').doc('p').set({'name': '997'});
    await e.root.collection('garage/p/budget').doc('b1').set({
      'item': 'Paint',
      'tutar': 100,
    });
    final a = await e.device(e.dbA), b = await e.device(e.dbB);
    a.protectTtl = const Duration(seconds: 1);
    a.serverGet = (q) async {
      await Future<void>.delayed(const Duration(seconds: 2));
      return q.get(const GetOptions(source: Source.server));
    };
    final first = await a.protectedDelete(
      [
        DelTarget(
          ref: a.budgetRef('p').doc('b1'),
          key: refKey(XlKind.budget, 'p', 'b1'),
          label: 'Paint',
          keep: (_) => const [],
        ),
      ],
      of: 'scenario',
      what: 'Deleting',
    );
    a.serverGet = (q) => q.get(const GetOptions(source: Source.server));
    final log = (await b.migrations()).firstWhere((m) => m.id == first.run);
    final c = await b.cancelProtected(log);
    final fin = await a.finishProtected(log);
    await e.settle(500);
    final line = await e.server('users/${e.uid}/garage/p/budget/b1');
    final st = await e.server('users/${e.uid}/migrations/${first.run}');
    check(c.name == 'confirmed', 'cancel confirmed');
    check(st?['status'] == 'cancelled', 'run cancelled');
    check(line != null && line['deleting'] == null, 'line kept, no mark');
    check(fin.deleted.isEmpty, 'Finish after Cancel deletes nothing');
    b.dispose();
    return [
      'cancel: ${c.name}',
      'Finish after cancel: ${fin.state.name}: ${fin.message}',
    ];
  }),

  Scenario('V22chunk', 'document copy stopped after chunk 1, then undone', (
    e,
  ) async {
    await e.root.collection('garage').doc('p').set({'name': '997'});
    final w = e.dbA.batch();
    for (var i = 0; i < 250; i++) {
      w.set(e.root.collection('garage/p/docs').doc('d$i'), {
        'kind': 'Manual',
        'title': 'Manual $i',
        'url': 'https://store/users/u/cars/p/docs/d$i.pdf',
      });
    }
    await w.commit();
    final a = await e.device(e.dbA);
    await e.until(() => a.carDocsOf('p').length == 250, 'A sees 250 docs');
    a.onCopyChunk = (n) async {
      if (n == 1) throw StateError('connection lost');
    };
    final (s, why) = await a.runDocCopy(
      docCopyPlan('p', a.carDocsOf('p'), a.library),
    );
    a.onCopyChunk = null;
    await e.dbA.waitForPendingWrites();
    await e.settle(3000);
    final copied = (await e.serverAll('users/${e.uid}/library')).length;
    final log = (await a.migrations()).firstWhere(
      (m) => m.kind == 'docs-to-library',
    );
    final (us, kept) = await a.undoDocCopy(log);
    await e.dbA.waitForPendingWrites();
    await e.settle(800);
    final after = (await e.serverAll('users/${e.uid}/library')).length;
    final old = (await e.serverAll('users/${e.uid}/garage/p/docs')).length;
    check(s.name != 'confirmed', 'copy reported as not complete (${s.name})');
    check(copied == 200, 'chunk 1 landed, chunk 2 did not ($copied)');
    check(after == 0, 'undo removed the copies that landed ($after left)');
    check(old == 250, 'old car records untouched ($old)');
    return [
      'copy: ${s.name} ${why.take(2).join(' / ')}; log ${log.status} '
          'ok ${log.data['ok']} failed ${log.data['failed']}',
      'library after copy: $copied; undo: ${us.name}, kept ${kept.length}; '
          'library after undo: $after',
    ];
  }),
  // ---------------- BA-V5 remainder: real Storage (emulator) ----------
  Scenario('BAV5st', 'car delete on real Storage keeps diecast pictures', (
    e,
  ) async {
    final fs = FirebaseStorage.instance;
    final u = 'users/${e.uid}';
    final jpg = SettableMetadata(contentType: 'image/jpeg');
    final pdf = SettableMetadata(contentType: 'application/pdf');
    final bytes = Uint8List.fromList(List.filled(64, 7));
    Future<String> put(String path, SettableMetadata m) async {
      final r = fs.ref(path);
      await r.putData(bytes, m);
      // The emulator hands out http://127.0.0.1 URLs; the app stores the
      // production form, so the records get that (same bucket and path).
      return 'https://firebasestorage.googleapis.com/v0/b/'
          '${r.bucket}/o/${Uri.encodeComponent(path)}?alt=media&token=t';
    }

    // Diecast pictures (as the diecast app names them) and car files.
    await put('$u/images/dc1.jpg', jpg);
    await put('$u/images/dc1_t.jpg', jpg);
    final own = await put('$u/cars/x/photos/a.jpg', jpg);
    final shared = await put('$u/cars/x/docs/dx.pdf', pdf);
    final other = await put('$u/cars/p/photos/b.jpg', jpg);
    await e.root.collection('items').doc('dc1').set({
      'name': 'Porsche 911 1:18',
      'imgUrl': 'https://example.invalid/images/dc1.jpg',
    });
    await e.root.collection('garage').doc('x').set({'name': 'UAT 997'});
    await e.root.collection('garage').doc('p').set({'name': '997'});
    await e.root.collection('garage/x/photos').doc('a').set({'url': own});
    await e.root.collection('garage/p/photos').doc('b').set({'url': other});
    // A library document the deleted car shares with car p.
    await e.root.collection('library').doc('dx').set({
      'kind': 'Manual',
      'title': 'Manual',
      'url': shared,
      'cars': ['x', 'p'],
    });
    final a = await e.device(e.dbA);
    await e.until(() => a.car('x') != null, 'A loads');
    final store = FirebaseFileStore(fs);
    check(store.pathOf(own) == '$u/cars/x/photos/a.jpg', 'URL maps to path');
    final r = await a.deleteCar('x', files: store);
    await e.settle(800);
    final left = <String>{
      ...await store.listAll('$u/images'),
      ...await store.listAll('$u/cars'),
    };
    check(r.records.name == 'confirmed', 'car deleted (${r.records.name})');
    check(left.contains('$u/images/dc1.jpg'), 'diecast picture kept');
    check(left.contains('$u/images/dc1_t.jpg'), 'diecast thumbnail kept');
    check(!left.contains('$u/cars/x/photos/a.jpg'), 'car\'s own photo removed');
    check(left.contains('$u/cars/x/docs/dx.pdf'), 'shared library file kept');
    check(left.contains('$u/cars/p/photos/b.jpg'), 'other car\'s photo kept');
    return [
      'deleteCar: ${r.records.name}; removed ${r.filesRemoved}; '
          'left ${r.filesLeft}; kept note: ${r.filesKept}',
      'Storage afterwards: ${left.toList()..sort()}',
    ];
  }),
  // ---------------- knowledge export (read-only) ----------------
  Scenario('KX', 'knowledge export reads everything, writes nothing', (
    e,
  ) async {
    await e.root.collection('garage').doc('p').set({'name': '997'});
    await e.root.collection('garage/p/build').doc('BUILDaaaaaaaaaaaaaaa').set({
      'part': 'Fabric protection',
      'place': 'Fitted',
      'origin': 'Original',
    });
    await e.root.collection('garage/p/photos').doc('PHOTOaaaaaaaaaaaaaaa').set({
      'url': 'https://x/a.jpg',
      'items': ['BUILDaaaaaaaaaaaaaaa'],
      'taken': Timestamp.fromDate(DateTime.utc(2025, 7, 9)),
    });
    await e.root.collection('items').doc('dc1').set({'name': 'Diecast 911'});
    final a = await e.device(e.dbA);
    await e.until(() => a.car('p') != null, 'A loads');
    Future<String> snapshot() async => [
      for (final c in ['garage', 'garage/p/build', 'garage/p/photos', 'items'])
        for (final d in await e.serverAll('users/${e.uid}/$c'))
          '$c/${d.id}=${d.data()}',
    ].join('\n');
    final before = await snapshot();
    final recs = await a.readCarKnowledge('p');
    final ex = carExport(
      carId: 'p',
      records: recs,
      carIds: const ['p'],
      exportedAt: 'now',
      appVersion: 'emu',
    );
    final zip = exportZip([('997', ex)], exportedAt: 'now', appVersion: 'emu');
    await e.settle(500);
    final after = await snapshot();
    final rs = (ex['records'] as List).cast<Map<String, Object?>>();
    final photo = rs.firstWhere((r) => r['collection'] == 'photos');
    check(before == after, 'nothing written');
    check(rs.length == 3, 'car, build entry, photo (no diecast): ${rs.length}');
    check(
      (photo['fields'] as Map)['taken'] == '2025-07-09T00:00:00.000Z',
      'timestamp as ISO: ${(photo['fields'] as Map)['taken']}',
    );
    check(zip.isNotEmpty, 'zip built');
    return ['records ${ex['counts']}; zip ${zip.length} bytes'];
  }),
  // ---------------- full backup and restore (2027-01-01) ----------------
  Scenario('BKP', 'full backup to a folder, restored for another user', (
    e,
  ) async {
    final fs = FirebaseStorage.instance;
    Future<String> up(String path, int size, String type) async {
      final r = fs.ref('users/${e.uid}/$path');
      await r.putData(
        Uint8List.fromList([for (var i = 0; i < size; i++) i * 7 % 251]),
        SettableMetadata(contentType: type),
      );
      return r.getDownloadURL();
    }

    final car = e.root.collection('garage').doc('p');
    await car.set({'name': '997'});
    final photo = {
      'url': await up('cars/p/p1.jpg', 3000000, 'image/jpeg'),
      'thumb': await up('cars/p/p1_t.jpg', 900, 'image/jpeg'),
      'taken': Timestamp(1752019200, 5000),
      'car': car,
      'raw': Blob(Uint8List.fromList([1, 2, 255])),
      'n': [40.0, 1.25, null, true],
    };
    await car.collection('photos').doc('ph').set(photo);
    await car.collection('costs').doc('x1').set({'tutar': 9.99, 'pb': 'USD'});
    await e.root.collection('library').doc('man').set({
      'url': await up('library/files/f1/plan 1.dwg', 50, 'application/acad'),
    });
    await e.root.collection('items').doc('dc1').set({'name': 'Diecast'});
    final chosen = await browserFolder('bkp-${e.uid}');
    final folder = await backupPlace(chosen);
    check(folder.name == backupFolderName, 'folder ${folder.name}');
    check((await backupPlace(folder)).name == folder.name, 'same place');
    final r = await makeBackup(
      user: e.dbA.collection('users').doc(e.uid),
      files: FirebaseBackupFiles(),
      to: folder,
      at: '2027-01-01T18:30:05',
      appVersion: 'emu',
    );
    check(r.files == 3 && r.copied == 3, 'files ${r.files}, new ${r.copied}');
    check(r.lost.isEmpty, 'lost ${r.lost}');
    final again = await makeBackup(
      user: e.dbA.collection('users').doc(e.uid),
      files: FirebaseBackupFiles(),
      to: folder,
      at: '2027-01-02T18:30:05',
      appVersion: 'emu',
    );
    check(again.copied == 0, 'second backup copies nothing: ${again.copied}');

    final other = (await FirebaseAuth.instance.createUserWithEmailAndPassword(
      email: 'restored-${e.uid.toLowerCase()}@uat.test',
      password: 'uat-only-123',
    )).user!.uid;
    final me = e.dbA.collection('users').doc(other);
    final b = await findBackup(await restorePlace(chosen));
    final (records, files) = await restoreBackup(
      b: b,
      folder: folder,
      user: me,
      files: FirebaseBackupFiles(),
    );
    final d =
        (await me
                .collection('garage/p/photos')
                .doc('ph')
                .get(const GetOptions(source: Source.server)))
            .data()!;
    check('${d['url']}'.contains('users%2F$other%2Fcars'), 'url ${d['url']}');
    check(d['taken'] == photo['taken'], 'timestamp ${d['taken']}');
    check(
      (d['car'] as DocumentReference).path == 'users/$other/garage/p',
      'ref',
    );
    check('${(d['raw'] as Blob).bytes}' == '[1, 2, 255]', 'bytes');
    final back = await fs.ref('users/$other/cars/p/p1.jpg').getData(4000000);
    check(back?.length == 3000000 && back![1000] == 7000 % 251, 'photo bytes');
    final dwg = await fs
        .ref('users/$other/library/files/f1/plan 1.dwg')
        .getMetadata();
    check(dwg.contentType == 'application/acad', 'type ${dwg.contentType}');
    check(
      !(await me.collection('items').get()).docs.any((_) => true),
      'no diecast records',
    );
    var refused = false;
    try {
      await restoreBackup(
        b: b,
        folder: folder,
        user: me,
        files: FirebaseBackupFiles(),
      );
    } on BackupError {
      refused = true;
    }
    check(refused, 'a second restore is refused');
    return ['records $records, files $files'];
  }),
  // ---------------- own exchange rates (2026-12-08) ----------------
  Scenario(
    'OWN',
    'own rates: diecast rate import no longer reaches the garage',
    (e) async {
      await e.root.collection('meta').doc('kur').set({
        'rows': [
          {'d': '2025-01-02', 'u': 35.0, 'e': 36.0},
        ],
      });
      await e.root.collection('garage').doc('p').set({'name': '997'});
      final a = await e.device(e.dbA), b = await e.device(e.dbB);
      await e.until(() => a.rates.isNotEmpty, 'A reads the old table');
      a.saveRates([const Rate('2025-01-02', 35.0, 36.0)], own: true);
      await e.until(() => a.ownRates.isNotEmpty, 'own table filled');
      final s = await a.switchToOwnRates(days: 1);
      await e.until(() => b.ownRatesOn, 'B sees the switch');
      // The diecast app (any device) replaces its table.
      await e.dbB.doc('users/${e.uid}/meta/kur').set({
        'rows': [
          {'d': '2020-01-01', 'u': 6.0, 'e': 7.0},
        ],
      });
      await e.settle(800);
      check(s.name == 'confirmed', 'switch confirmed');
      check(a.rates.single.date == '2025-01-02', 'A keeps its own rates');
      check(b.rates.single.date == '2025-01-02', 'B keeps its own rates');
      b.dispose();
      return [
        'A rates ${a.rates.map((r) => r.date)}; B ${b.rates.map((r) => r.date)}',
      ];
    },
  ),
  // ---------------- Stage 2, R3 (Gemini doc 34) ----------------
  Scenario(
    'ALLOC',
    'two devices, two NEW Work done records, the same cost at the same time',
    (e) async {
      await e.root.collection('garage').doc('p').set({'name': '997'});
      await e.root
          .collection('garage')
          .doc('p')
          .collection('costs')
          .doc('b')
          .set({
            'item': 'Bolts and nuts',
            'tutar': 100.0,
            'pb': 'EUR',
            'tarih': '2026-08-21',
          });
      final a = await e.device(e.dbA), b = await e.device(e.dbB);
      await e.until(() => a.costsOf('p').isNotEmpty, 'A sees the cost');
      await e.until(() => b.costsOf('p').isNotEmpty, 'B sees the cost');
      Map<String, dynamic> job(String t) => {
        'tarih': '2026-09-01',
        'title': t,
        'lines': [
          {
            'item': 'Bolts',
            'costIds': ['b'],
            'shares': {'b': 60.0},
          },
        ],
      };
      // Both start before either has seen the other's job.
      final ra = a.saveJobAllocated('p', job('Front struts'));
      final rb = b.saveJobAllocated('p', job('Rear arms'));
      final res = await Future.wait([ra, rb]);
      await e.settle(800);
      final jobs = await e.serverAll('users/${e.uid}/garage/p/jobs');
      final c = await e.server('users/${e.uid}/garage/p/costs/b');
      final oks = res.where((r) => r.ok).length;
      check(oks == 1, 'exactly one allocation passes: $oks');
      check(jobs.length == 1, 'one job written: ${jobs.length}');
      check(c?['tutar'] == 100.0, 'cost amount untouched');
      check((c?['alloc'] as List?)?.length == 1, 'alloc lists one job');
      check(c?['allocRev'] == 1, 'counter 1: ${c?['allocRev']}');
      b.dispose();
      return [
        'results ${[for (final r in res) r.ok ? 'ok' : r.message]}',
        'alloc ${c?['alloc']} rev ${c?['allocRev']}',
      ];
    },
  ),
  // ---------------- Stage 3 (proposal §5, board doc 35) ----------------
  Scenario(
    'PIECE',
    'two devices fit the SAME piece in two Work done records at once',
    (e) async {
      await e.root.collection('garage').doc('p').set({'name': '997'});
      final build = e.root.collection('garage').doc('p').collection('build');
      await build.doc('l').set({'name': 'Fog light left', 'place': 'Fitted'});
      await build.doc('r').set({'name': 'Fog light right', 'place': 'Fitted'});
      await e.root.collection('inventory').doc('fog').set({
        'name': 'LED fog light',
        'state': 'In stock',
        'createdAt': '2026-05-02',
      });
      final a = await e.device(e.dbA), b = await e.device(e.dbB);
      await e.until(() => a.items.isNotEmpty, 'A sees the part');
      await e.until(() => b.items.isNotEmpty, 'B sees the part');
      Map<String, dynamic> job(String t, String slot) => {
        'tarih': '2026-09-01',
        'title': t,
        'lines': const [],
        'parts': [
          {'e': 'p1', 'act': 'fitted', 'item': 'fog', 'slot': slot},
        ],
      };
      final res = await Future.wait([
        a.saveJobAllocated('p', job('Left fog', 'l')),
        b.saveJobAllocated('p', job('Right fog', 'r')),
      ]);
      await e.settle(800);
      final it = await e.server('users/${e.uid}/inventory/fog');
      final h = (it?['history'] as List?) ?? const [];
      final fits = h.where((x) => (x as Map)['act'] == 'fitted').length;
      final oks = res.where((r) => r.ok).length;
      check(oks == 1, 'exactly one fit passes: $oks');
      check(fits == 1, 'one fitted event: $fits');
      check(it?['state'] == 'Fitted', 'fitted: ${it?['state']}');
      b.dispose();
      return [
        'results ${[for (final r in res) r.ok ? 'ok' : r.message]}',
        'slot ${it?['slot']}, events ${h.length}',
      ];
    },
  ),
  Scenario(
    'GCOST',
    'two devices charge the SAME garage cost (shelf use + job share) at once',
    (e) async {
      await e.root.collection('garage').doc('p').set({'name': '997'});
      await e.root.collection('garage').doc('m').set({'name': 'Mustang'});
      await e.root
          .collection('garage')
          .doc('p')
          .collection('build')
          .doc('t')
          .set({'name': 'Door trim', 'place': 'Fitted'});
      await e.root.collection('gcosts').doc('g').set({
        'item': 'Trim clips x10',
        'tutar': 10.0,
        'pb': 'USD',
        'tarih': '2026-04-01',
      });
      await e.root.collection('inventory').doc('c').set({
        'name': 'Trim clip',
        'state': 'In stock',
        'costCar': '@garage',
        'cost': 'g',
        'unitCost': 2.0,
        'pb': 'USD',
        'createdAt': '2026-04-01',
      });
      await e.root.collection('shelf').doc('s').set({
        'name': 'Clip box',
        'costCar': '@garage',
        'cost': 'g',
        'uses': [
          {'id': 'u0', 'tarih': '2026-05-01', 'car': 'm', 'charge': 7.0},
        ],
      });
      final a = await e.device(e.dbA), b = await e.device(e.dbB);
      await e.until(
        () => a.items.isNotEmpty && a.gcosts.isNotEmpty,
        'A sees the part and the garage cost',
      );
      await e.until(() => b.shelf.isNotEmpty, 'B sees the shelf');
      // 7 charged already; 2 (piece) + 2 (charge) would be 11 > 10.
      final res = await Future.wait([
        a.saveJobAllocated('p', {
          'tarih': '2026-09-01',
          'title': 'Door trim',
          'lines': const [],
          'parts': [
            {'e': 'p1', 'act': 'fitted', 'item': 'c', 'slot': 't'},
          ],
        }),
        b.saveShelfUse('s', {'tarih': '2026-09-01', 'car': 'm', 'charge': 2.0}),
      ]);
      await e.settle(800);
      final g = await e.server('users/${e.uid}/gcosts/g');
      final sh = await e.server('users/${e.uid}/shelf/s');
      final jobs = await e.serverAll('users/${e.uid}/garage/p/jobs');
      var total = 0.0;
      for (final u in (sh?['uses'] as List?) ?? const []) {
        total += (((u as Map)['charge'] as num?) ?? 0).toDouble();
      }
      for (final j in jobs) {
        for (final l in (j['lines'] as List?) ?? const []) {
          final v = ((l as Map)['shares'] as Map?)?['@garage:g'];
          if (v is num) total += v.toDouble();
        }
      }
      final oks = res.where((r) => r.ok).length;
      check(oks == 1, 'exactly one passes: $oks');
      check(total <= 10.01, 'total never above the cost: $total');
      check(g?['tutar'] == 10.0, 'garage cost amount untouched');
      b.dispose();
      return [
        'results ${[for (final r in res) r.ok ? 'ok' : r.message]}',
        'charged total $total; alloc ${g?['alloc']} rev ${g?['allocRev']}',
      ];
    },
  ),
];
