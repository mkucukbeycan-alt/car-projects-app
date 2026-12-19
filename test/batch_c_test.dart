// Batch C (v0.21.0): correctness and clarity. One or more regression
// tests per item: ARC-06, ARC-10, ARC-14, AUD-18-02, AUD-18-03,
// AUD-18-04/06, AUD-18-05, BB-06. Integration runs use a disposable
// in-memory Firestore (fake_cloud_firestore); no live data is touched.
import 'dart:async';

import 'package:carprojects/importer.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/packages.dart';
import 'package:carprojects/plan.dart';
import 'package:carprojects/reimport.dart';
import 'package:carprojects/screens/maint.dart';
import 'package:carprojects/store.dart';
import 'package:carprojects/sync.dart';
import 'package:carprojects/systems.dart';
import 'package:carprojects/widgets.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

WishItem w(
  String id, {
  String status = 'Open',
  bool must = true,
  String parent = '',
  Map<String, dynamic> more = const {},
}) => WishItem(id, {
  'title': id,
  'status': status,
  'must': must,
  'parent': parent,
  ...more,
});

Future<void> settleDown() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class _Tracked extends ChangeNotifier {
  bool gone = false;
  @override
  void dispose() {
    gone = true;
    super.dispose();
  }
}

void main() {
  group('ARC-06 only what is in the project counts', () {
    List<WishItem> base() => [
      w('P', more: {'project': true}),
      w('Paint', parent: 'P', status: 'Done', more: {'effort': 90}),
      w('Trim', parent: 'P', more: {'effort': 1}),
    ];

    test('outside items, nice-to-haves and merged tasks change nothing', () {
      final before = carProject(base())!;
      expect(before.frac, closeTo(90 / 91, 1e-9));
      final after = carProject([
        ...base(),
        w('Must do outside the project'),
        w('Nice to have in it', parent: 'P', must: false),
        w('Merged in it', parent: 'P', status: 'Merged'),
        w('Dropped in it', parent: 'P', status: 'Dropped'),
      ])!;
      expect(after.frac, before.frac);
      expect(after.count, before.count);
    });

    test('no project, no percentage (garage, dossier, overview share it)', () {
      expect(carProject([w('A'), w('B', status: 'Done')]), isNull);
    });
  });

  group('ARC-10 maintenance done: date as known, km only for today', () {
    final oil = MaintItem('m1', {'item': 'Engine oil', 'years': 1});
    Job job(String id, String tarih, {int? km}) => Job(id, {
      'tarih': tarih,
      'title': 'Engine oil',
      'maint': ['m1'],
      'km': ?km,
    });

    test('km is suggested only for today', () {
      expect(kmPrefill('2026-12-07', '2026-12-07', 95000), 95000);
      expect(kmPrefill('2026-11-30', '2026-12-07', 95000), isNull);
      expect(kmPrefill('2026-11', '2026-12-07', 95000), isNull);
      expect(kmPrefill('2025', '2026-12-07', 95000), isNull);
      expect(kmPrefill('', '2026-12-07', 95000), isNull);
    });

    test('a month is kept as a month; a year gives a due year only', () {
      expect(doneEntry('2025-07', null), '2025-07');
      var d = dueOf(oil, '2026-12-07', jobs: [job('j1', '2025')]);
      expect(d.year, 2026);
      expect(d.state, DueState.thisYear);
      d = dueOf(oil, '2026-12-07', jobs: [job('j1', '2025-07')]);
      expect(d.last, '2025-07');
      expect(d.year, 2026);
    });

    test('unknown date: earlier history kept, no false deadline', () {
      final known = job('j1', '2024-05-10', km: 80000);
      final unknown = job('j2', '', km: 90000); // date unknown, km known
      final before = dueOf(oil, '2026-12-07', jobs: [known]);
      final after = dueOf(oil, '2026-12-07', jobs: [known, unknown]);
      expect(after.last, before.last, reason: 'earlier history stays');
      expect(after.year, before.year, reason: 'no new deadline from it');
      expect(after.state, before.state);
      expect(unknown.km, 90000, reason: 'km kept independently of the date');
      final none = dueOf(oil, '2026-12-07', jobs: [unknown]);
      expect(none.state, DueState.unknown);
      expect(none.year, isNull);
    });
  });

  group('ARC-14 combined records and one level only', () {
    test('"Combined from" lists both links; amounts stay on the records', () {
      final keep = w('Replace AOS', more: {'budget': 'b1', 'job': 'j1'});
      final drop = w('AOS Yenileme', more: {'budget': 'b2', 'job': 'j2'});
      final (k, _) = combineData(
        keep,
        drop,
        title: 'Replace AOS',
        today: '2026-12-07',
      );
      final survivor = WishItem('Replace AOS', k);
      expect(survivor.budget, 'b1', reason: 'its own line, counted once');
      final from = combinedFrom(survivor).single;
      expect(from.title, 'AOS Yenileme');
      expect(from.budget, 'b2');
      expect(from.job, 'j2');
    });

    test('no loops: not into itself, its task, or a task', () {
      final all = [
        w('Pkg'),
        w('Task', parent: 'Pkg'),
        w('Other'),
        w('Loop1', parent: 'Loop2'),
        w('Loop2', parent: 'Loop1'),
      ];
      WishItem by(String id) => all.firstWhere((x) => x.id == id);
      expect(canNest(by('Other'), 'Pkg', all), isTrue);
      expect(canNest(by('Other'), 'Other', all), isFalse, reason: 'itself');
      // Any depth since 2026-12-19 (jobs inside jobs, like parts).
      expect(canNest(by('Pkg'), 'Other', all), isTrue, reason: 'has tasks');
      expect(canNest(by('Other'), 'Task', all), isTrue, reason: 'depth 2');
      expect(canNest(by('Pkg'), 'Task', all), isFalse, reason: 'own task');
      expect(canNest(by('Loop1'), 'Loop2', all), isFalse, reason: 'loop');
      expect(
        parentChoices(by('Other'), all).map((x) => x.id),
        isNot(contains('Other')),
      );
      expect(parentChoices(by('Pkg'), all).map((x) => x.id), ['Other']);
    });
  });

  test('AUD-18-02 emptying "Now" clears the change date at once', () {
    expect(specChangeDate('', '2019-04'), '');
    expect(specChangeDate('  ', '2019-04'), '');
    // Retyped after clearing: the old date does not come back.
    var tarih = specChangeDate('', '2019-04');
    tarih = specChangeDate('RWD', tarih);
    expect(tarih, '');
    expect(specChangeDate('RWD', '2019-04'), '2019-04');
  });

  test('AUD-18-03 a two-system note is listed once, the other is a label', () {
    final n = NoteEntry('n1', {
      'kind': 'Question',
      'title': 'Starter relay',
      'system': 'Engine',
      'also': ['Electrical'],
      'status': 'Open',
    });
    final other = NoteEntry('n2', {
      'kind': 'Question',
      'title': 'Fuse box',
      'system': 'Electrical',
      'status': 'Open',
    });
    final g = groupByMainSystem([n, other], (NoteEntry x) => x.system);
    final total = g.fold<int>(0, (s, e) => s + e.value.length);
    expect(total, 2, reason: 'counted once each');
    expect(g.firstWhere((e) => e.key == 'Engine').value, [n]);
    expect(g.firstWhere((e) => e.key == 'Electrical').value, [other]);
    expect(n.also, ['Electrical'], reason: 'shown as a label, searchable');
  });

  test('AUD-18-04/06 counters count tasks, a package row says its tasks', () {
    final all = [
      w('Coolant'),
      w('Pump', parent: 'Coolant'),
      w('Hoses', parent: 'Coolant', status: 'Done'),
      w('Thermostat', parent: 'Coolant'),
      w('Old', status: 'Merged'),
      w('Mirror'),
    ];
    bool must(WishItem x) => x.must && x.status == 'Open';
    expect(taskCount(all, must), 3, reason: 'Pump, Thermostat, Mirror');
    final kids = childrenOf(all)['Coolant']!;
    expect(packageSummary(kids), '3 tasks · 1 done');
  });

  group('AUD-18-05 dialog controllers are disposed', () {
    test('after the closing animation, not during it', () async {
      final c = _Tracked();
      disposeAfterDialog([c]);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(c.gone, isFalse);
      await Future<void>.delayed(const Duration(milliseconds: 900));
      expect(c.gone, isTrue);
    });

    testWidgets('the done dialog opens and closes repeatedly', (t) async {
      final car = Car('p', {'name': '997', 'km': 95000});
      final m = MaintItem('m1', {'item': 'Engine oil', 'years': 1});
      final got = <String?>[];
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () async => got.add(await askDone(c, m, car)),
              child: const Text('go'),
            ),
          ),
        ),
      );
      for (var i = 0; i < 3; i++) {
        await t.tap(find.text('go'));
        await t.pumpAndSettle();
        expect(find.text('Done: Engine oil'), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (x) => x is EditableText && x.controller.text == '95000',
          ),
          findsOneWidget,
          reason: 'today: the car\'s km is suggested',
        );
        await t.tap(find.text(i.isEven ? 'Cancel' : 'Save'));
        await t.pumpAndSettle();
        await t.pump(const Duration(seconds: 2));
      }
      expect(t.takeException(), isNull);
      // Cancel, Save, Cancel. Saved today with the suggested km.
      expect(got.length, 3);
      expect(got[0], isNull);
      expect(got[1], endsWith('|95000'));
      expect(got[2], isNull);
    });
  });

  group(
    'BB-06 four outcomes: confirmed, not confirmed yet, failed, partial',
    () {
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
      Future<(FakeFirebaseFirestore, Store, ImportPlan)> setUp(int n) async {
        final db = FakeFirebaseFirestore();
        await db.collection('users').doc(uid).collection('garage').doc('p').set(
          {'name': '997'},
        );
        final st = Store(uid, db: db)
          ..syncWait = const Duration(milliseconds: 40);
        st.serverGet = (q) => q.get();
        st.start();
        await settleDown();
        final p = ImportPlan('f.xlsx');
        p.costs.addAll([for (var i = 1; i <= n; i++) cost(i)]);
        return (db, st, p);
      }

      Future<int> costsIn(FakeFirebaseFirestore db) async =>
          (await db.collection('users/$uid/garage/p/costs').get()).docs.length;

      test('confirmed', () async {
        final (db, st, p) = await setUp(3);
        final r = await st.applyImport(
          p,
          st.planImport(p, 'p'),
          ReimportChoices(),
          carId: 'p',
        );
        expect(r.run, ImportRun.confirmed);
        expect(r.written, 3);
        expect(await costsIn(db), 3);
      });

      test(
        'slow server: "not confirmed yet", never "nothing imported"',
        () async {
          final (db, st, p) = await setUp(3);
          final slow = Completer<void>();
          st.onImportTx = (part) => part == -1 ? slow.future : Future.value();
          final r = await st.applyImport(
            p,
            st.planImport(p, 'p'),
            ReimportChoices(),
            carId: 'p',
          );
          expect(r.run, ImportRun.pending);
          expect(r.state, SyncState.pending);
          expect(r.skipped.join(' '), contains('Not confirmed yet'));
          expect(r.skipped.join(' '), isNot(contains('Nothing was imported')));
          expect(r.skipped.join(' '), contains('Do not import again yet'));
          // The server answers later: a notice says so.
          slow.complete();
          await settleDown();
          await Future<void>.delayed(const Duration(milliseconds: 20));
          expect(st.notice, contains('has now confirmed'));
          expect(await costsIn(db), 0, reason: 'records were not sent');
        },
      );

      test('refused: failed, nothing written', () async {
        final (db, st, p) = await setUp(3);
        st.onImportTx = (part) =>
            part == -1 ? Future.error(StateError('denied')) : Future.value();
        final r = await st.applyImport(
          p,
          st.planImport(p, 'p'),
          ReimportChoices(),
          carId: 'p',
        );
        expect(r.run, ImportRun.failed);
        expect(r.skipped.single, contains('Nothing was imported'));
        expect(r.written, 0);
        expect(await costsIn(db), 0);
      });

      test('two parts, the second refused: partial, the first kept', () async {
        final (db, st, p) = await setUp(101);
        st.onImportTx = (part) =>
            part == 1 ? Future.error(StateError('denied')) : Future.value();
        final r = await st.applyImport(
          p,
          st.planImport(p, 'p'),
          ReimportChoices(),
          carId: 'p',
        );
        expect(r.run, ImportRun.partial);
        expect(r.state, SyncState.failed);
        expect(r.written, 100);
        expect(await costsIn(db), 100);
        expect(
          r.skipped.join(' '),
          contains('not written: the server refused'),
        );
      });

      test('two parts, the second slow: partial, not "not written"', () async {
        final (_, st, p) = await setUp(101);
        final slow = Completer<void>();
        st.onImportTx = (part) => part == 1 ? slow.future : Future.value();
        final r = await st.applyImport(
          p,
          st.planImport(p, 'p'),
          ReimportChoices(),
          carId: 'p',
        );
        expect(r.run, ImportRun.partial);
        expect(r.state, SyncState.pending);
        expect(r.skipped.join(' '), contains('not confirmed yet'));
        expect(r.skipped.join(' '), contains('do not import again'));
        slow.complete();
        await settleDown();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(st.notice, contains('confirmed 1 more record'));
      });
    },
  );
}
