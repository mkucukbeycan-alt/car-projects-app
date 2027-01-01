// The full backup and its restore (owner 2027-01-01).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:carprojects/backup.dart';
import 'package:carprojects/screens/backup.dart';
import 'package:carprojects/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _any = GetOptions();

class MemFolder implements BackupFolder {
  @override
  final String name;
  MemFolder([this.name = 'chosen']);
  final subs = <String, MemFolder>{};
  @override
  Future<MemFolder?> sub(String name, {bool create = false}) async =>
      create ? subs[name] ??= MemFolder(name) : subs[name];
  final files = <String, Uint8List>{};
  int writes = 0;

  /// How many more times saving a path fails.
  final fail = <String, int>{};
  @override
  Future<List<String>> names(String dir) async => [
    for (final k in files.keys)
      if (!k.contains('/')) k,
  ];
  @override
  Future<int?> size(String path) async => files[path]?.length;
  @override
  Future<Uint8List> read(String path) async => files[path]!;
  @override
  Future<void> write(String path, Uint8List bytes) async {
    writes++;
    final left = fail[path] ?? 0;
    if (left > 0) {
      fail[path] = left - 1;
      files[path] = Uint8List(0); // what the browser leaves behind
      throw BackupError('$path: InvalidStateError');
    }
    files[path] = bytes;
  }
}

class MemFiles implements BackupFiles {
  final files = <String, (Uint8List, String)>{};
  int reads = 0;
  String url(String path, [String token = 'new']) =>
      'https://firebasestorage.googleapis.com/v0/b/b.app/o/'
      '${Uri.encodeComponent(path)}?alt=media&token=$token';
  @override
  Future<List<String>> list(String folder) async => [
    for (final k in files.keys)
      if (k.startsWith('$folder/')) k,
  ];
  @override
  Future<StoredFile> info(String path) async {
    final (b, t) = files[path]!;
    return StoredFile(b.length, base64Encode(md5.convert(b).bytes), t);
  }

  @override
  Future<Uint8List> read(String path) async {
    reads++;
    return files[path]!.$1;
  }

  @override
  Future<String> write(String path, Uint8List bytes, String type) async {
    files[path] = (bytes, type);
    return url(path);
  }
}

Uint8List _b(String s) => utf8.encode(s);

/// A garage of [uid] with a record in every collection and three files.
Future<(FakeFirebaseFirestore, MemFiles)> _full(String uid) async {
  final db = FakeFirebaseFirestore();
  final files = MemFiles();
  final u = db.collection('users').doc(uid);
  final photo = 'users/$uid/cars/p/p1.jpg';
  final manual = 'users/$uid/library/files/f1/wiring plan.dwg';
  files.files[photo] = (_b('photo'), 'image/jpeg');
  files.files['users/$uid/cars/p/p1_t.jpg'] = (_b('t'), 'image/jpeg');
  files.files[manual] = (_b('drawing'), 'application/acad');
  for (final c in backupRoot) {
    await u.collection(c).doc(c == 'garageSettings' ? 'main' : 'p').set({
      'name': 'in $c',
    });
  }
  for (final c in backupPerCar) {
    await u.collection('garage/p/$c').doc('x1').set({'name': 'in $c'});
  }
  await u.collection('garage/p/photos').doc('ph').set({
    'url': files.url(photo, 'old'),
    'gone': files.url('users/$uid/cars/p/deleted.jpg', 'old'),
    'other': 'https://example.com/a.jpg?x=1',
    'at': Timestamp(1767225600, 123000000),
    'nested': [
      {'n': 1.5, 'whole': 40.0, 'none': null, 'yes': true},
    ],
  });
  await u.collection('library').doc('man').set({
    'note': 'See ${files.url(manual, 'old')} first',
    'car': u.collection('garage').doc('p'),
  });
  await u.collection('meta').doc('kur').set({'rows': []});
  await u.collection('items').doc('diecast').set({'name': 'not ours'});
  return (db, files);
}

Future<BackupResult> _make(
  FakeFirebaseFirestore db,
  MemFiles files,
  MemFolder to, {
  String uid = 'old',
  String at = '2027-01-01T18:30:05',
}) => makeBackup(
  user: db.collection('users').doc(uid),
  files: files,
  to: to,
  at: at,
  appVersion: 'test',
  from: _any,
  pause: Duration.zero,
);

void main() {
  test('every collection the app uses is in the backup', () {
    final used = <String>{};
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      for (final m in RegExp(
        r"collection\('([^'$]+)'\)",
      ).allMatches(f.readAsStringSync())) {
        used.add(m[1]!);
      }
    }
    expect(used, {...backupRoot, ...backupPerCar, 'users', 'meta'});
  });

  test('backup, then restore into another account: all the same', () async {
    final (db, files) = await _full('old');
    final folder = MemFolder();
    final r = await _make(db, files, folder);
    expect(r.files, 3);
    expect(r.copied, 3);
    expect(r.lost, ['cars/p/deleted.jpg']);
    expect(
      folder.files.keys,
      containsAll([
        'records-2027-01-01T18-30-05.json',
        'files/cars/p/p1.jpg',
        'files/library/files/f1/wiring plan.dwg',
      ]),
    );
    final text = utf8.decode(folder.files[r.name]!);
    expect(text, isNot(contains('not ours')), reason: 'no diecast records');

    final db2 = FakeFirebaseFirestore();
    final files2 = MemFiles();
    final me = db2.collection('users').doc('new');
    final b = await findBackup(folder);
    expect(b.cars, 1);
    final (records, n) = await restoreBackup(
      b: b,
      folder: folder,
      user: me,
      files: files2,
      from: _any,
    );
    expect(records, r.records);
    expect(n, 3);
    expect(files2.files.keys, contains('users/new/cars/p/p1.jpg'));
    expect(
      files2.files['users/new/library/files/f1/wiring plan.dwg']!.$2,
      'application/acad',
    );
    for (final c in backupPerCar) {
      final d = await me.collection('garage/p/$c').doc('x1').get();
      expect(d.data(), {'name': 'in $c'}, reason: c);
    }
    final ph = (await me.collection('garage/p/photos').doc('ph').get()).data()!;
    expect(ph['url'], files2.url('users/new/cars/p/p1.jpg'));
    expect(ph['other'], 'https://example.com/a.jpg?x=1');
    expect(ph['at'], Timestamp(1767225600, 123000000));
    expect(ph['nested'], [
      {'n': 1.5, 'whole': 40.0, 'none': null, 'yes': true},
    ]);
    final man = (await me.collection('library').doc('man').get()).data()!;
    expect(man['note'], startsWith('See https://'));
    expect(man['note'], contains('users%2Fnew%2Flibrary'));
    expect((man['car'] as DocumentReference).path, 'users/new/garage/p');
  });

  test(
    'a second backup copies only new files and is the one restored',
    () async {
      final (db, files) = await _full('old');
      final folder = MemFolder();
      await _make(db, files, folder);
      files.files['users/old/cars/p/p2.jpg'] = (_b('second'), 'image/jpeg');
      files.reads = 0;
      final r = await _make(db, files, folder, at: '2027-02-01T10:00:00');
      expect(r.copied, 1);
      expect(files.reads, 1);
      expect((await findBackup(folder)).name, r.name);
    },
  );

  test('a garage with records is never restored into', () async {
    final (db, files) = await _full('old');
    final folder = MemFolder();
    await _make(db, files, folder);
    final before = (await readRecords(
      db.collection('users').doc('old'),
      from: _any,
    )).toString();
    await expectLater(
      restoreBackup(
        b: await findBackup(folder),
        folder: folder,
        user: db.collection('users').doc('old'),
        files: files,
        from: _any,
      ),
      throwsA(isA<BackupError>()),
    );
    final after = (await readRecords(
      db.collection('users').doc('old'),
      from: _any,
    )).toString();
    expect(after, before);
  });

  test('a missing or damaged file is found before any record', () async {
    final (db, files) = await _full('old');
    final folder = MemFolder();
    await _make(db, files, folder);
    final good = folder.files.remove('files/cars/p/p1.jpg')!;
    await expectLater(findBackup(folder), throwsA(isA<BackupError>()));
    folder.files['files/cars/p/p1.jpg'] = _b('phot0'); // same size
    final db2 = FakeFirebaseFirestore();
    final me = db2.collection('users').doc('new');
    await expectLater(
      restoreBackup(
        b: await findBackup(folder),
        folder: folder,
        user: me,
        files: MemFiles(),
        from: _any,
      ),
      throwsA(isA<BackupError>()),
    );
    expect(await garageIsEmpty(me, from: _any), isTrue);
    expect(good, isNotEmpty);
  });

  test('a stopped backup says so; the same folder finishes it', () async {
    final (db, files) = await _full('old');
    final folder = MemFolder();
    await expectLater(
      makeBackup(
        user: db.collection('users').doc('old'),
        files: files,
        to: folder,
        at: '2027-01-01T18:30:05',
        appVersion: '',
        from: _any,
        stopped: () => folder.files.isNotEmpty,
      ),
      throwsA(isA<BackupStopped>()),
    );
    await expectLater(findBackup(folder), throwsA(isA<BackupError>()));
    await _make(db, files, folder, at: '2027-01-01T18:40:00');
    expect((await findBackup(folder)).files, hasLength(3));
    // A later one that was stopped does not hide the whole one.
    files.files['users/old/cars/p/p9.jpg'] = (_b('new'), 'image/jpeg');
    await _make(db, files, folder, at: '2027-03-01T09:00:00');
    folder.files.remove('files/cars/p/p9.jpg');
    final b = await findBackup(folder);
    expect(b.at, '2027-01-01T18:40:00');
    expect(b.passed, ['records-2027-03-01T09-00-00.json']);
  });

  test('a file that fails is tried again and the rest goes on', () async {
    final (db, files) = await _full('old');
    final folder = MemFolder()..fail['files/cars/p/p1.jpg'] = 2;
    final r = await _make(db, files, folder);
    expect(r.failed, isEmpty);
    expect(r.copied, 3);
    expect((await findBackup(folder)).files, hasLength(3));
  });

  test(
    'a file that keeps failing is listed; the rest can be restored',
    () async {
      final (db, files) = await _full('old');
      final folder = MemFolder()..fail['files/cars/p/p1.jpg'] = 99;
      final r = await _make(db, files, folder);
      expect(r.failed.keys, ['cars/p/p1.jpg']);
      expect(r.files, 2);
      final b = await findBackup(folder);
      expect(b.unsaved, ['cars/p/p1.jpg']);
      final (_, n) = await restoreBackup(
        b: b,
        folder: folder,
        user: FakeFirebaseFirestore().collection('users').doc('new'),
        files: MemFiles(),
        from: _any,
      );
      expect(n, 2);
      // The next one into the same folder adds just that file.
      folder.fail.clear();
      final r2 = await _make(db, files, folder, at: '2027-01-01T19:00:00');
      expect((r2.copied, r2.failed.length), (1, 0));
      expect((await findBackup(folder)).unsaved, isEmpty);
    },
  );

  test('many scattered failures in one run are all made good', () async {
    final (db, files) = await _full('old');
    final folder = MemFolder();
    for (var i = 0; i < 60; i++) {
      files.files['users/old/cars/p/n$i.jpg'] = (_b('n$i'), 'image/jpeg');
      if (i.isEven) folder.fail['files/cars/p/n$i.jpg'] = 1 + i % 3;
    }
    final r = await _make(db, files, folder);
    expect(r.failed, isEmpty);
    expect((await findBackup(folder)).files, hasLength(63));
  });

  test('a never finished folder: a damaged file of the same size', () async {
    final (db, files) = await _full('old');
    final folder = MemFolder();
    folder.files['files/cars/p/p1.jpg'] = _b('phot0');
    folder.files['files/cars/p/p1_t.jpg'] = _b('t');
    final r = await _make(db, files, folder);
    expect(r.copied, 2); // the good one is kept
    expect(folder.files['files/cars/p/p1.jpg'], _b('photo'));
  });

  test('when nothing can be saved it stops instead of going on', () async {
    final (db, files) = await _full('old');
    final folder = MemFolder();
    for (var i = 0; i < 40; i++) {
      files.files['users/old/cars/p/n$i.jpg'] = (_b('n$i'), 'image/jpeg');
      folder.fail['files/cars/p/n$i.jpg'] = 99;
    }
    await expectLater(_make(db, files, folder), throwsA(isA<BackupError>()));
    expect(files.reads, lessThan(20));
  });

  test('a backup never mixes with the owner\'s own files', () async {
    final (db, files) = await _full('old');
    final chosen = MemFolder('Project')
      ..files['README.txt'] = _b('mine')
      ..files['records-2027-01-01T18-20-00.json'] = _b('{}'); // stopped try
    final to = await backupPlace(chosen) as MemFolder;
    await _make(db, files, to);
    expect(chosen.files['README.txt'], _b('mine'));
    expect(chosen.files, hasLength(2));
    // The same place again, whether he picks the outer or the inner folder.
    expect(await backupPlace(chosen), same(to));
    expect(await backupPlace(to), same(to));
    expect(await restorePlace(chosen), same(to));
    expect(await restorePlace(to), same(to));
    // A finished backup made straight into a folder stays there.
    final direct = MemFolder('GarageBackup');
    await _make(db, files, direct);
    expect(await backupPlace(direct), same(direct));
    expect(await restorePlace(direct), same(direct));
  });

  testWidgets('the page backs up into the picked folder', (t) async {
    final (db, files) = (await t.runAsync(() => _full('u')))!;
    final folder = MemFolder();
    backupFiles = () => files;
    pickFolder = ({required write}) async => folder;
    final st = Store('u', db: db)..carsLoaded = true;
    Future<void> show() => t.pumpWidget(
      StoreScope(
        store: st,
        child: MaterialApp(
          key: UniqueKey(),
          theme: ThemeData(brightness: Brightness.dark),
          home: const BackupPage(),
        ),
      ),
    );
    MemFolder? made() => folder.subs[backupFolderName];
    canPickFolder = () => false;
    await show();
    expect(find.textContaining('Chrome or Edge on a computer'), findsOneWidget);
    expect(find.text('Restore from a folder'), findsNothing);

    canPickFolder = () => true;
    await show();
    expect(find.text('No full backup yet.'), findsOneWidget);
    await t.runAsync(() async {
      await t.tap(find.text('Choose a folder and back up'));
      for (var i = 0; i < 40 && made()?.files['README.txt'] == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await t.pumpAndSettle();
    expect(find.textContaining('Backup complete:'), findsOneWidget);
    expect(find.textContaining('1 photo or document file was'), findsOneWidget);
    final s = await t.runAsync(() => st.garageSettingsRef.get());
    expect(s!.data()!['lastBackup'], isNotEmpty);
  });
}
