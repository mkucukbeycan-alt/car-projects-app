// Owner 2026-12-15: the Porsche battery was recorded twice ("Varta ... Akü"
// and "Varta ... Battery"). Merge keeps one record and moves every link of
// the other to it; purchases are never changed.
import 'package:carprojects/models.dart';
import 'package:carprojects/part_history.dart';
import 'package:carprojects/screens/inventory.dart' show ItemPage;
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'parts_first_test.dart' show loadFonts, shots;
import 'stage3_test.dart' show carDoc, col, garage, settleDown;

const aku = 'Varta Silver Dynamic H3 12 V 100 Ah Akü';
const bat = 'Varta Silver Dynamic H3 12 V 100 Ah Battery';

void main() {
  test('merged record: own values win, the other fills gaps', () {
    final keep = Item('a', {
      'name': aku,
      'state': 'Fitted',
      'carId': 'p',
      'note': 'fitted by me',
    });
    final gone = Item('b', {
      'name': bat,
      'partNo': '600 402 083',
      'costCar': 'p',
      'cost': 'buy',
      'unitCost': 9000,
      'note': 'from the record',
      'history': [
        {'id': 'h1', 'act': 'state', 'date': '2026-09-12', 'state': 'In stock'},
      ],
    });
    final m = mergedItem(keep, gone, date: '2026-12-15');
    expect(m['name'], aku);
    expect(m['state'], 'Fitted');
    expect(m['partNo'], '600 402 083');
    expect(m['cost'], 'buy');
    expect(m['note'], 'fitted by me\nfrom the record');
    final acts = [for (final h in m['history'] as List) h['act']];
    expect(acts, ['baseline', 'state', 'merged']);
    // The fitted record stays fitted after the merge.
    expect(
      currentState(m['history'] as List<Map<String, dynamic>>).state?.state,
      'Fitted',
    );
  });

  testWidgets('part page: merge Battery into Akü, links move', (t) async {
    if (shots) await t.runAsync(loadFonts);
    t.view.physicalSize = const Size(1236, 3600);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    late Store st;
    late dynamic db;
    await t.runAsync(() async {
      final (d, s) = await garage();
      db = d;
      st = s;
      await carDoc(db, 'p').collection('costs').doc('buy').set({
        'item': aku,
        'tutar': 9000,
        'pb': 'TRY',
        'tarih': '2026-09-12',
      });
      await col(db, 'inventory').doc('aku').set({
        'name': aku,
        'state': 'Fitted',
        'carId': 'p',
        'costCar': 'p',
        'cost': 'buy',
        'unitCost': 9000,
        'createdAt': '2026-09-12',
      });
      await col(db, 'inventory').doc('bat').set({
        'name': bat,
        'state': 'In stock',
        'carId': 'p',
        'createdAt': '2026-12-01',
      });
      await carDoc(db, 'p').collection('photos').doc('ph').set({
        'file': 'x.jpg',
        'parts': ['bat'],
      });
      await carDoc(db, 'p').collection('jobs').doc('j').set({
        'title': 'Battery changed',
        'tarih': '2026-09-12',
        'parts': [
          {'e': 'p1', 'act': 'fitted', 'item': 'bat'},
        ],
      });
      await settleDown();
    });
    final item = st.item('aku')!;
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        builder: (c, child) => StoreScope(store: st, child: child!),
        home: Builder(
          builder: (c) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(
                c,
              ).push(MaterialPageRoute(builder: (_) => ItemPage(item: item))),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Recorded twice? Merge…'));
    await t.pumpAndSettle();
    if (shots) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/merge/0-part-page.png'),
      );
    }
    await t.tap(find.text('Recorded twice? Merge…'));
    await t.pumpAndSettle();
    await t.tap(find.text(bat));
    await t.pumpAndSettle();
    expect(find.text('Merge: one part recorded twice'), findsOneWidget);
    expect(find.textContaining('“$bat” is deleted'), findsOneWidget);
    if (shots) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/merge/1-merge-dialog.png'),
      );
    }
    await t.tap(find.text('Merge'));
    await t.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await settleDown();
    });
    await t.pumpAndSettle();

    final inv = (await t.runAsync(() => col(db, 'inventory').get()))!.docs;
    expect(inv.where((d) => d.id == 'bat'), isEmpty);
    final kept = inv.firstWhere((d) => d.id == 'aku').data();
    expect(kept['cost'], 'buy');
    expect((kept['history'] as List).last['act'], 'merged');
    final ph = (await t.runAsync(
      () => carDoc(db, 'p').collection('photos').doc('ph').get(),
    ))!;
    expect(ph.data()!['parts'], ['aku']);
    final j = (await t.runAsync(
      () => carDoc(db, 'p').collection('jobs').doc('j').get(),
    ))!;
    expect((j.data()!['parts'] as List).single['item'], 'aku');
  });
}
