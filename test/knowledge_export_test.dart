// Read-only knowledge export (owner request 21:29Z): complete, linked, and
// it changes nothing. Real Store code on a disposable in-memory Firestore.
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:carprojects/knowledge_export.dart';
import 'package:carprojects/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

const uid = 'u';
const buildId = 'BUILDaaaaaaaaaaaaaaa';
const photoId = 'PHOTOaaaaaaaaaaaaaaa';
const costId = 'COSTaaaaaaaaaaaaaaaa';
const budgetId = 'BUDGETaaaaaaaaaaaaaa';
const libId = 'LIBaaaaaaaaaaaaaaaaa';
const itemId = 'ITEMaaaaaaaaaaaaaaaa';

Future<Map<String, String>> dump(FakeFirebaseFirestore db) async {
  // Every document under users/u, as text: the before/after comparison.
  final out = <String, String>{};
  final root = db.collection('users').doc(uid);
  for (final c in [
    'garage',
    'inventory',
    'shelf',
    'parts',
    'library',
    'items',
    'migrations',
    'meta',
  ]) {
    for (final d in (await root.collection(c).get()).docs) {
      out['$c/${d.id}'] = '${d.data()}';
      if (c == 'garage') {
        for (final s in [
          'build',
          'photos',
          'costs',
          'budget',
          'notes',
          'wish',
          'jobs',
          'maint',
          'docs',
          'xlkeys',
        ]) {
          for (final x in (await d.reference.collection(s).get()).docs) {
            out['$c/${d.id}/$s/${x.id}'] = '${x.data()}';
          }
        }
      }
    }
  }
  return out;
}

void main() {
  test('every record, its links, original values; nothing changes', () async {
    final db = FakeFirebaseFirestore();
    final root = db.collection('users').doc(uid);
    final car = root.collection('garage').doc('p');
    await car.set({'name': '997', 'currency': 'EUR'});
    await root.collection('garage').doc('m').set({'name': 'Mustang'});
    await car.collection('build').doc(buildId).set({
      'part': 'Fabric protection',
      'place': 'Fitted',
      'origin': 'Original',
      'tags': ['Refinished'],
      'confidence': 'Confirmed',
      'number': '000.043.205.33',
    });
    await car.collection('photos').doc(photoId).set({
      'url': 'https://x/a.jpg',
      'items': [buildId],
      'taken': Timestamp.fromDate(DateTime.utc(2025, 7, 9)),
    });
    await car.collection('budget').doc(budgetId).set({'item': 'Interior'});
    await car.collection('costs').doc(costId).set({
      'item': 'Leather kit',
      'tutar': 80,
      'budget': budgetId,
      'srcKey': 'Harcamalar/No 7',
      'xl': {'item': 'Leather kit', 'tutar': 80},
    });
    await root.collection('library').doc(libId).set({
      'title': 'Interior care guide',
      'cars': ['p'],
    });
    await root.collection('inventory').doc(itemId).set({
      'name': 'Fuse 175A',
      'carId': 'p',
      'costCar': 'p',
      'cost': costId,
    });
    // Diecast models and the Mustang's records are not part of the 997.
    await root.collection('items').doc('dc1').set({'name': 'Diecast 911'});
    await root.collection('garage/m/costs').doc('mc').set({'item': 'Other'});
    final st = Store(uid, db: db)..serverGet = (q) => q.get();
    st.start();
    await Future<void>.delayed(Duration.zero);
    final before = await dump(db);

    final recs = await st.readCarKnowledge('p');
    final e = carExport(
      carId: 'p',
      records: recs,
      carIds: const ['p', 'm'],
      exportedAt: '2026-12-07T21:40:00Z',
      appVersion: '0.22.3',
    );
    expect(await dump(db), before, reason: 'the export writes nothing');

    final rs = (e['records'] as List).cast<Map<String, Object?>>();
    Map<String, Object?> rec(String id) => rs.firstWhere((r) => r['id'] == id);
    expect(rs.map((r) => r['collection']).toSet(), {
      'car',
      'build',
      'photos',
      'budget',
      'costs',
      'library',
      'inventory',
    });
    expect(rs.any((r) => r['id'] == 'dc1' || r['id'] == 'mc'), isFalse);
    final b = rec(buildId);
    expect(b['type'], 'Build sheet entry');
    expect(b['title'], 'Fabric protection');
    expect((b['fields'] as Map)['tags'], ['Refinished']);
    expect((b['links'] as Map)['mentionedBy'], ['photos/$photoId']);
    final p = rec(photoId);
    expect((p['fields'] as Map)['taken'], '2025-07-09T00:00:00.000Z');
    final c = rec(costId);
    expect((c['fields'] as Map)['xl'], {'item': 'Leather kit', 'tutar': 80});
    expect((c['links'] as Map)['to'], {'budget:p:$budgetId': 'a cost'});
    expect(((c['links'] as Map)['from'] as List).single, {
      'record': 'item::$itemId',
      'as': 'an inventory part',
    });
    expect((e['counts'] as Map)['build'], 1);

    final text = carExportText(e);
    expect(text, contains('### Fabric protection'));
    expect(text, contains('- origin: Original'));
    expect(text, contains('*mentioned by:* photos/$photoId'));

    final zip = ZipDecoder().decodeBytes(
      exportZip([('997', e)], exportedAt: 'now', appVersion: 'v'),
    );
    expect(zip.files.map((f) => f.name).toSet(), {
      '997.json',
      '997.md',
      'README.md',
    });
    final back = jsonDecode(utf8.decode(zip.findFile('997.json')!.content));
    expect((back['records'] as List).length, rs.length);
  });

  test('server unreadable: no export, nothing changes', () async {
    final db = FakeFirebaseFirestore();
    await db.collection('users').doc(uid).collection('garage').doc('p').set({
      'name': '997',
    });
    final st = Store(uid, db: db)
      ..serverGet = (q) => Future.error(StateError('offline'));
    expect(st.readCarKnowledge('p'), throwsStateError);
  });
}
