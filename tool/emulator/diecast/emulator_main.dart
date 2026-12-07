// Test-only (BA-V5 remainder, v0.22.2): runs the DIECAST app's own Store and
// backup importer against the local emulators, on a user that already holds
// car-app data, and reports which car-app documents and files it changed.
// Copied into a read-only clone of diecast-inventory-app by run_diecast.sh;
// never part of either app. Project id demo-garage: emulator only.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:diecastinventory/importer.dart';
import 'package:diecastinventory/models.dart';
import 'package:diecastinventory/store.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: const FirebaseOptions(
      apiKey: 'demo-key',
      appId: '1:1:web:1',
      messagingSenderId: '1',
      projectId: 'demo-garage',
      storageBucket: 'demo-garage.appspot.com',
    ),
  );
  final db = FirebaseFirestore.instance;
  db.useFirestoreEmulator('127.0.0.1', 8080);
  await FirebaseAuth.instance.useAuthEmulator('127.0.0.1', 9099);
  await FirebaseStorage.instance.useStorageEmulator('127.0.0.1', 9199);
  final fails = <String>[];
  void check(bool ok, String what) {
    if (!ok) fails.add(what);
  }

  final notes = <String>[];
  try {
    final u = (await FirebaseAuth.instance.createUserWithEmailAndPassword(
      email: 'diecast-${DateTime.now().millisecondsSinceEpoch}@uat.test',
      password: 'uat-only-123',
    )).user!;
    final root = db.collection('users').doc(u.uid);
    final up = 'users/${u.uid}';
    final fs = FirebaseStorage.instance;
    final jpg = SettableMetadata(contentType: 'image/jpeg');
    final bytes = Uint8List.fromList(List.filled(64, 7));

    // 1. Car-app data as v0.22.2 stores it (every root and kind of record).
    final car = <String, Map<String, dynamic>>{
      'garage/p': {'name': '997', 'currency': 'EUR'},
      'garage/p/costs/c1': {'item': 'Pump', 'tutar': 100, 'pb': 'USD'},
      'garage/p/budget/b1': {'item': 'Paint', 'tutar': 1000},
      'garage/p/maint/m1': {'item': 'Oil'},
      'garage/p/jobs/j1': {
        'title': 'Oil change',
        'maint': ['m1'],
      },
      'garage/p/build/x1': {'part': 'AOS'},
      'garage/p/photos/f1': {'url': 'https://x/cars/p/a.jpg'},
      'garage/p/notes/n1': {'text': 'note'},
      'garage/p/wish/w1': {'title': 'Spacers'},
      'garage/p/docs/d1': {'title': 'Manual'},
      'garage/p/xlkeys/k1': {'kind': 'cost', 'key': 'Harcamalar/No 1'},
      'inventory/i1': {'name': 'Fuse 175A', 'carId': 'p'},
      'shelf/s1': {'name': 'Wax'},
      'parts/sp1': {'name': 'Old spare'},
      'gcosts/g1': {'item': 'Rent'},
      'library/l1': {
        'title': 'PET catalogue',
        'cars': ['p'],
      },
      'migrations/r1': {'kind': 'protected-delete', 'status': 'done'},
      'meta/garage': {
        'order': ['p'],
      },
    };
    for (final MapEntry(:key, :value) in car.entries) {
      await root.firestore.doc('$up/$key').set(value);
    }
    final kurBefore = {
      'rows': [
        {'d': '2025-01-02', 'u': 35.1, 'e': 36.4},
        {'d': '2026-12-07', 'u': 42.0, 'e': 44.0},
      ],
    };
    await root.collection('meta').doc('kur').set(kurBefore);
    await fs.ref('$up/cars/p/photos/a.jpg').putData(bytes, jpg);
    await fs.ref('$up/cars/p/docs/d1.jpg').putData(bytes, jpg);

    // 2. A diecast session with its own Store: add, edit, move, delete
    // models, wishes, categories, settings, rates, then a backup import.
    final st = Store(u.uid, db: db)..start();
    await Future<void>.delayed(const Duration(milliseconds: 800));
    final id = st.saveItem({'name': 'Porsche 911 1:18', 'sheet': 1, 'no': 1});
    st.saveWish({'name': 'Mustang II 1:18'});
    st.saveSettings(.4, .12);
    st.saveCats([
      const Cat(1, 'Porsche', 'Porsche'),
      const Cat(2, 'Ford', 'Ford'),
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 800));
    st.moveItems(st.items.where((x) => x.id == id).toList(), 2);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    st.deleteItem(st.items.firstWhere((x) => x.id == id));
    final zip = Archive()
      ..addFile(
        ArchiveFile.bytes(
          'data.json',
          utf8.encode(
            jsonEncode({
              'items': [
                {'id': 'dc1', 'name': 'Ford Mustang 1:43', 'img': 'a1'},
              ],
              'wish': [
                {'id': 'dw1', 'name': 'Capri 1:18'},
              ],
              'kur': {
                'rows': [
                  ['2024-05-01', 32.0, 34.5],
                ],
              },
              'settings': {'faiz': .4, 'stopaj': .12},
              'cats': {
                'list': [
                  {'id': 1, 'label': 'Ford', 'xl': 'Ford'},
                ],
              },
            }),
          ),
        ),
      )
      ..addFile(ArchiveFile.bytes('images/a1.jpg', bytes));
    final sum = await importZip(st, zip, (_) {});
    await db.waitForPendingWrites();
    await Future<void>.delayed(const Duration(milliseconds: 800));
    notes.add(
      'diecast import: ${sum.items} models, ${sum.wish} wishes, '
      '${sum.rates} rate rows, ${sum.photos} photos uploaded',
    );

    // 3. What changed for the car app.
    final changed = <String>[];
    for (final MapEntry(:key, :value) in car.entries) {
      final now =
          (await db
                  .doc('$up/$key')
                  .get(const GetOptions(source: Source.server)))
              .data();
      if ('$now' != '$value') changed.add(key);
    }
    final kurNow =
        (await db
                .doc('$up/meta/kur')
                .get(const GetOptions(source: Source.server)))
            .data();
    Future<List<String>> list(String p) async {
      final out = <String>[];
      Future<void> walk(Reference r) async {
        final l = await r.listAll();
        out.addAll(l.items.map((i) => i.fullPath));
        for (final x in l.prefixes) {
          await walk(x);
        }
      }

      await walk(fs.ref(p));
      return out;
    }

    final carFiles = await list('$up/cars');
    final images = await list('$up/images');
    check(changed.isEmpty, 'car-app documents unchanged: $changed');
    check(carFiles.length == 2, 'car-app files untouched: $carFiles');
    check(
      images.any((x) => x.endsWith('/images/a1.jpg')),
      'diecast picture in its own folder',
    );
    final kurReplaced = '$kurNow' != '$kurBefore';
    notes
      ..add('car-app documents changed: ${changed.isEmpty ? 'none' : changed}')
      ..add('car-app files afterwards: ${carFiles..sort()}')
      ..add('diecast files: ${images..sort()}')
      ..add(
        'meta/kur (shared rates, RSK-KUR-01): '
        '${kurReplaced ? 'REPLACED by the diecast import: $kurNow' : 'unchanged'}',
      );
    st.dispose();
  } catch (e, s) {
    fails.add('error: $e ${'$s'.split('\n').take(4).join(' | ')}');
  }
  // ignore: avoid_print
  print(
    'EMU ${jsonEncode({'id': 'BAV5dc', 'title': 'diecast app session leaves car-app data untouched', 'pass': fails.isEmpty, if (fails.isNotEmpty) 'failed': fails, 'notes': notes})}',
  );
  // ignore: avoid_print
  print('EMU ${jsonEncode({'done': true})}');
}
