// The full backup and its restore (owner 2027-01-01: "Yes do all").
//
// A backup is a folder: one records file per backup, and every stored photo
// and document once. The next backup into the same folder adds only the
// files that are new. A restore puts all of it back under the same record
// ids, but only into an account whose garage is empty: it never merges into
// or overwrites records, and it reads everything back to check it.
//
// Nothing here is specific to a screen, the browser or Firebase Storage, so
// it is tested as it is.
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart' show md5;

/// Collections under users/{uid} that belong to the garage.
/// test/backup_test.dart checks that none the app uses is left out.
const backupRoot = [
  'garage',
  'inventory',
  'shelf',
  'parts',
  'gcosts',
  'library',
  'rates',
  'garageSettings',
  'migrations',
];

/// Collections under each car.
const backupPerCar = [
  'costs',
  'budget',
  'maint',
  'jobs',
  'build',
  'photos',
  'notes',
  'docs',
  'wish',
  'xlkeys',
];

/// The two records still read from the diecast app's place until the
/// garage's own rates are switched on. Restored only where missing.
const backupMeta = ['meta/kur', 'meta/garage'];

/// Folders of stored files under users/{uid}.
const backupFolders = ['cars', 'library'];

/// The collections that must be empty before a restore. The app writes
/// settings and rates by itself, so those don't count.
const _mustBeEmpty = [
  'garage',
  'inventory',
  'shelf',
  'parts',
  'gcosts',
  'library',
];

/// A reason to stop, said as it is.
class BackupError implements Exception {
  final String message;
  const BackupError(this.message);
  @override
  String toString() => message;
}

/// He tapped Stop.
class BackupStopped implements Exception {
  const BackupStopped();
}

/// The folder of a backup, on the computer or in a test. Paths use '/'.
abstract class BackupFolder {
  String get name;

  /// The folder [name] right in this one; null when it isn't there.
  Future<BackupFolder?> sub(String name, {bool create = false});
  Future<List<String>> names(String dir); // files right in [dir]
  Future<int?> size(String path); // null: not there
  Future<Uint8List> read(String path);
  Future<void> write(String path, Uint8List bytes);
}

/// The folder a backup makes for itself inside the chosen one.
const backupFolderName = 'MKs Garage backup';

Future<bool> _isOurs(BackupFolder f) async {
  if (f.name == backupFolderName) return true;
  if (await f.size('README.txt') == null) return false;
  return utf8
      .decode(await f.read('README.txt'), allowMalformed: true)
      .startsWith(_readme.split('\n').first);
}

/// Where a backup into [chosen] goes: [chosen] itself when it is a backup
/// already, else a folder of its own in it, so that nothing of the owner's
/// is mixed with it or replaced (2027-01-01: a project folder was chosen).
Future<BackupFolder> backupPlace(BackupFolder chosen) async =>
    await _isOurs(chosen)
    ? chosen
    : (await chosen.sub(backupFolderName, create: true))!;

/// Where the backup in [chosen] is, for a restore.
Future<BackupFolder> restorePlace(BackupFolder chosen) async =>
    await chosen.sub(backupFolderName) ?? chosen;

/// What is known of one stored file.
class StoredFile {
  final int size;
  final String md5; // base64, as Firebase gives it; '' unknown
  final String type;
  const StoredFile(this.size, this.md5, this.type);
}

/// The app's stored files. Paths are full: users/{uid}/…
abstract class BackupFiles {
  Future<List<String>> list(String folder);
  Future<StoredFile> info(String path);
  Future<Uint8List> read(String path);

  /// Stores a file and returns its address (download URL).
  Future<String> write(String path, Uint8List bytes, String type);
}

// ---- Record values as JSON and back ----

const _tag = '__mk';

/// A stored value as JSON, in a way [decodeValue] turns back into the same
/// value. An unknown type is an error: nothing is saved half.
Object? encodeValue(Object? v, String userRoot) {
  if (v == null || v is String || v is bool || v is num) return v;
  if (v is Timestamp) {
    return {_tag: 'time', 's': v.seconds, 'n': v.nanoseconds};
  }
  if (v is DateTime) return encodeValue(Timestamp.fromDate(v), userRoot);
  if (v is GeoPoint) {
    return {_tag: 'place', 'lat': v.latitude, 'lon': v.longitude};
  }
  if (v is Blob) return {_tag: 'bytes', 'b': base64Encode(v.bytes)};
  if (v is DocumentReference) {
    if (!v.path.startsWith('$userRoot/')) {
      throw BackupError('A record points outside the garage: ${v.path}');
    }
    return {_tag: 'ref', 'p': v.path.substring(userRoot.length + 1)};
  }
  if (v is Map) {
    if (v.containsKey(_tag)) throw const BackupError('Unreadable record.');
    return {
      for (final e in v.entries) '${e.key}': encodeValue(e.value, userRoot),
    };
  }
  if (v is Iterable) return [for (final x in v) encodeValue(x, userRoot)];
  throw BackupError(
    'A record holds an unknown kind of value (${v.runtimeType}).',
  );
}

Object? decodeValue(Object? v, DocumentReference<Map<String, dynamic>> user) {
  if (v is Map) {
    return switch (v[_tag]) {
      'time' => Timestamp((v['s'] as num).toInt(), (v['n'] as num).toInt()),
      'place' => GeoPoint(
        (v['lat'] as num).toDouble(),
        (v['lon'] as num).toDouble(),
      ),
      'bytes' => Blob(base64Decode('${v['b']}')),
      'ref' => user.firestore.doc('${user.path}/${v['p']}'),
      null => <String, dynamic>{
        for (final e in v.entries) '${e.key}': decodeValue(e.value, user),
      },
      _ => throw const BackupError('This backup is from a newer app.'),
    };
  }
  if (v is List) return [for (final x in v) decodeValue(x, user)];
  return v;
}

/// The same value always as the same text, whatever the order of its keys.
String _canon(Object? v) {
  if (v is Map) {
    final ks = [for (final k in v.keys) '$k']..sort();
    return '{${ks.map((k) => '${jsonEncode(k)}:${_canon(v[k])}').join(',')}}';
  }
  if (v is List) return '[${v.map(_canon).join(',')}]';
  if (v is num && v == v.roundToDouble() && v.abs() < 1e15) {
    return '${v.toInt()}'; // 40 and 40.0 are the same number in the browser
  }
  return jsonEncode(v);
}

/// An address of a file in Firebase Storage, also inside a longer text.
final _fileUrl = RegExp(
  r'https?://[^\s"<>?]+/v0/b/[^/\s]+/o/([^?\s"<>]+)\?[^\s"<>]*',
);

/// The storage path in an address, or null when it isn't one.
String? _pathIn(Match m) {
  try {
    return Uri.decodeComponent(m[1]!);
  } catch (_) {
    return null;
  }
}

/// [v] with every address of a stored file replaced by what [swap] gives
/// for its path; null leaves it.
Object? swapUrls(Object? v, String? Function(String path) swap) {
  if (v is String) {
    return v.replaceAllMapped(_fileUrl, (m) {
      final p = _pathIn(m);
      return (p == null ? null : swap(p)) ?? m[0]!;
    });
  }
  if (v is Map) {
    return {for (final e in v.entries) '${e.key}': swapUrls(e.value, swap)};
  }
  if (v is List) return [for (final x in v) swapUrls(x, swap)];
  return v;
}

// ---- Backup ----

/// How far it is, in words and as a part of 1 (null: not known).
typedef BackupStep = void Function(String words, double? part);

class BackupResult {
  final String name; // the records file
  final int records, files, copied;

  /// Files that records point to but that are not stored any more.
  final List<String> lost;

  /// Files that could not be saved, with the reason of the last try.
  final Map<String, String> failed;
  const BackupResult(
    this.name,
    this.records,
    this.files,
    this.copied,
    this.lost, [
    this.failed = const {},
  ]);
}

const _format = 'mks-garage-backup';
const _version = 1;

Future<void> _each<T>(
  List<T> all,
  int atOnce,
  Future<void> Function(T x) work,
) async {
  var next = 0;
  Object? error;
  StackTrace? stack;
  Future<void> run() async {
    while (next < all.length && error == null) {
      final x = all[next++];
      try {
        await work(x);
      } catch (e, s) {
        error ??= e;
        stack ??= s;
      }
    }
  }

  await Future.wait([for (var i = 0; i < atOnce; i++) run()]);
  if (error != null) Error.throwWithStackTrace(error!, stack!);
}

/// Every record of the garage under [user], from the server: path below the
/// user -> its encoded fields.
Future<Map<String, Map<String, Object?>>> readRecords(
  DocumentReference<Map<String, dynamic>> user, {
  GetOptions from = const GetOptions(source: Source.server),
}) async {
  final out = <String, Map<String, Object?>>{};
  Map<String, Object?> enc(Map<String, dynamic> d) =>
      (encodeValue(d, user.path) as Map).cast<String, Object?>();
  Future<List<String>> read(String col) async {
    final q = await user.firestore.collection('${user.path}/$col').get(from);
    for (final d in q.docs) {
      out['$col/${d.id}'] = enc(d.data());
    }
    return [for (final d in q.docs) d.id];
  }

  for (final c in backupRoot) {
    final ids = await read(c);
    if (c != 'garage') continue;
    for (final id in ids) {
      for (final sub in backupPerCar) {
        await read('garage/$id/$sub');
      }
    }
  }
  for (final p in backupMeta) {
    final d = await user.firestore.doc('${user.path}/$p').get(from);
    if (d.exists) out[p] = enc(d.data()!);
  }
  return out;
}

/// Makes a backup of [user]'s garage in [to]. [at] is the time as
/// 2027-01-01T18:30:05. Files already in the folder are not copied again.
/// A file that can't be saved is tried again later and, if it still fails,
/// listed in the result; the rest of the backup is whole without it.
Future<BackupResult> makeBackup({
  required DocumentReference<Map<String, dynamic>> user,
  required BackupFiles files,
  required BackupFolder to,
  required String at,
  required String appVersion,
  GetOptions from = const GetOptions(source: Source.server),
  BackupStep? step,
  bool Function()? stopped,
  Duration pause = const Duration(seconds: 2),
}) async {
  void check() {
    if (stopped?.call() ?? false) throw const BackupStopped();
  }

  step?.call('Reading the records…', null);
  final records = await readRecords(user, from: from);
  if (!records.keys.any((k) => k.startsWith('garage/'))) {
    throw const BackupError('There is no car to back up.');
  }
  check();
  step?.call('Listing the photos and documents…', null);
  final root = '${user.path}/';
  final paths = <String>{
    for (final f in backupFolders) ...await files.list('$root$f'),
  };
  final pointed = <String>{};
  swapUrls(records, (p) {
    if (p.startsWith(root)) pointed.add(p);
    return null;
  });
  final lost = [
    for (final p in pointed)
      if (!paths.contains(p)) p.substring(root.length),
  ]..sort();
  final index = <String, StoredFile>{};
  var n = 0;
  await _each(paths.toList()..sort(), 6, (p) async {
    check();
    index[p.substring(root.length)] = await _again(pause, () => files.info(p));
    step?.call('Checking file ${++n} of ${paths.length}', n / paths.length);
  });
  final name = 'records-${at.replaceAll(':', '-')}.json';
  // README.txt is written last, so without it no backup here was ever
  // finished: then a file that is there is read, not judged by its size.
  final finished = await _sizeOf(to, 'README.txt') != null;
  Future<void> saveRecords(Map<String, String> unsaved) =>
      _again(pause, () async {
        final text = jsonEncode({
          'format': _format,
          'version': _version,
          'at': at,
          'app': appVersion,
          'records': records,
          'files': {
            for (final p in index.keys.toList()..sort())
              if (!unsaved.containsKey(p))
                p: {
                  'size': index[p]!.size,
                  'md5': index[p]!.md5,
                  'type': index[p]!.type,
                },
          },
          'lost': lost,
          'unsaved': unsaved.keys.toList()..sort(),
        });
        await to.write(name, utf8.encode(text));
        if (utf8.decode(await to.read(name), allowMalformed: true) != text) {
          throw const BackupError('The records file was not saved correctly.');
        }
      });
  await saveRecords(const {});

  var copied = 0;
  n = 0;
  Future<void> save(String p) async {
    final f = index[p]!;
    final path = 'files/$p';
    if (await _sizeOf(to, path) == f.size &&
        (finished || _same(await to.read(path), f))) {
      return;
    }
    final b = await files.read('$root$p');
    if (!_same(b, f)) {
      throw BackupError('The file $p did not arrive whole.');
    }
    await to.write(path, b);
    if (!_same(await to.read(path), f)) {
      throw BackupError('The file $p was not saved whole.');
    }
    copied++;
  }

  // A file that fails waits until the others are done, so that whatever held
  // it (a sync program, a virus scanner) has let go. Ten in a row is not
  // about one file: the folder, the disk or the connection is gone.
  var failed = <String, String>{};
  var inARow = 0;
  await _each(index.keys.toList(), 3, (p) async {
    check();
    try {
      await save(p);
      inARow = 0;
    } catch (e) {
      if (++inARow >= 10) rethrow;
      failed[p] = '$e';
    }
    n++;
    step?.call('Saving file $n of ${index.length}', n / index.length);
  });
  for (var turn = 1; turn <= 3 && failed.isNotEmpty; turn++) {
    step?.call('Trying ${failed.length} of the files again…', null);
    await Future<void>.delayed(pause * turn);
    final still = <String, String>{};
    for (final p in failed.keys) {
      check();
      try {
        await save(p);
      } catch (e) {
        still[p] = '$e';
      }
    }
    failed = still;
  }

  step?.call('Checking the backup…', null);
  for (final e in index.entries) {
    if (!failed.containsKey(e.key) &&
        await _sizeOf(to, 'files/${e.key}') != e.value.size) {
      failed[e.key] = 'It is not in the folder any more.';
    }
  }
  if (failed.isEmpty) {
    await _again(pause, () => to.write('README.txt', utf8.encode(_readme)));
  } else {
    await saveRecords(failed);
  }
  return BackupResult(
    name,
    records.length,
    index.length - failed.length,
    copied,
    lost,
    failed,
  );
}

/// The size of a file in the folder; null when it isn't there or the folder
/// can't say, which is then treated as not saved.
Future<int?> _sizeOf(BackupFolder to, String path) async {
  try {
    return await to.size(path);
  } catch (_) {
    return null;
  }
}

/// [work], tried up to three times.
Future<T> _again<T>(Duration pause, Future<T> Function() work) async {
  for (var turn = 1; ; turn++) {
    try {
      return await work();
    } catch (_) {
      if (turn == 3) rethrow;
      await Future<void>.delayed(pause * turn);
    }
  }
}

bool _same(Uint8List b, StoredFile f) =>
    b.length == f.size &&
    (f.md5.isEmpty || base64Encode(md5.convert(b).bytes) == f.md5);

const _readme = '''
MK's Garage: full backup

records-<date>.json  every record, one file for each backup
files/               every photo and document, kept once for all backups

Back up into this same folder again: only new files are added.
To restore: sign in to the app with an account whose garage is empty, then
Settings > Full backup > Restore, and pick this folder.
The records include prices and personal papers. Keep this folder private.
''';

// ---- Restore ----

/// A backup found in a folder, checked and ready to restore.
class FoundBackup {
  final String name, at, app;
  final Map<String, Object?> records;
  final Map<String, StoredFile> files;

  /// Newer backups in the folder that are not whole.
  final List<String> passed;

  /// Files that this backup could not save.
  final List<String> unsaved;
  const FoundBackup(
    this.name,
    this.at,
    this.app,
    this.records,
    this.files, [
    this.passed = const [],
    this.unsaved = const [],
  ]);

  int get cars =>
      records.keys.where((k) => RegExp(r'^garage/[^/]+$').hasMatch(k)).length;
}

/// The newest whole backup in [folder]. A newer one that was stopped half
/// way or is damaged is passed over ([FoundBackup.passed]). Throws when none
/// is whole, with what is wrong with the newest.
Future<FoundBackup> findBackup(BackupFolder folder) async {
  final names = [
    for (final n in await folder.names(''))
      if (n.startsWith('records-') && n.endsWith('.json')) n,
  ]..sort();
  BackupError? first;
  final passed = <String>[];
  for (final name in names.reversed) {
    try {
      return await _readBackup(folder, name, passed);
    } on BackupError catch (e) {
      first ??= e;
      passed.add(name);
    }
  }
  throw first ?? const BackupError('There is no backup in this folder.');
}

Future<FoundBackup> _readBackup(
  BackupFolder folder,
  String name,
  List<String> passed,
) async {
  final Object? j;
  try {
    j = jsonDecode(utf8.decode(await folder.read(name)));
  } on FormatException {
    throw BackupError('$name is damaged and can\'t be read.');
  }
  if (j is! Map || j['format'] != _format) {
    throw BackupError('$name is not a backup of this app.');
  }
  if (j['version'] != _version) {
    throw const BackupError('This backup is from a newer app. Update first.');
  }
  final files = {
    for (final e in (j['files'] as Map).entries)
      '${e.key}': StoredFile(
        ((e.value as Map)['size'] as num).toInt(),
        '${e.value['md5']}',
        '${e.value['type']}',
      ),
  };
  final bad = <String>[
    for (final e in files.entries)
      if (await folder.size('files/${e.key}') != e.value.size) e.key,
  ];
  if (bad.isNotEmpty) {
    throw BackupError(
      '${bad.length} of ${files.length} files are missing or incomplete in '
      'this folder (first: ${bad.first}). Nothing was restored.',
    );
  }
  return FoundBackup(
    name,
    '${j['at']}',
    '${j['app']}',
    (j['records'] as Map).cast<String, Object?>(),
    files,
    passed,
    [for (final p in (j['unsaved'] as List?) ?? const []) '$p'],
  );
}

/// Whether [user] has no garage records at all.
Future<bool> garageIsEmpty(
  DocumentReference<Map<String, dynamic>> user, {
  GetOptions from = const GetOptions(source: Source.server),
}) async {
  for (final c in _mustBeEmpty) {
    final q = await user.firestore
        .collection('${user.path}/$c')
        .limit(1)
        .get(from);
    if (q.docs.isNotEmpty) return false;
  }
  return true;
}

/// Puts [b] from [folder] into [user]'s empty garage, then reads every
/// record back and compares. Returns how many records and files.
Future<(int, int)> restoreBackup({
  required FoundBackup b,
  required BackupFolder folder,
  required DocumentReference<Map<String, dynamic>> user,
  required BackupFiles files,
  GetOptions from = const GetOptions(source: Source.server),
  BackupStep? step,
}) async {
  if (!await garageIsEmpty(user, from: from)) {
    throw const BackupError(
      'This garage is not empty. A backup is only restored into an empty '
      'one, so nothing can be overwritten.',
    );
  }
  // Files first: nothing shows in the app until they are all there.
  final urls = <String, String>{};
  var n = 0;
  await _each(b.files.keys.toList(), 3, (p) async {
    final f = b.files[p]!;
    final bytes = await folder.read('files/$p');
    if (!_same(bytes, f)) {
      throw BackupError('The file $p in the backup is damaged.');
    }
    urls[p] = await files.write('${user.path}/$p', bytes, f.type);
    n++;
    step?.call('Restoring file $n of ${b.files.length}', n / b.files.length);
  });

  // Addresses hold the old account and a key of their own: each becomes the
  // address of the restored file.
  String? swap(String path) {
    final m = RegExp(r'^users/[^/]+/(.+)$').firstMatch(path);
    return m == null ? null : urls[m[1]];
  }

  final db = user.firestore;
  final want = <String, Object?>{};
  for (final e in b.records.entries) {
    if (e.key.startsWith('meta/') &&
        (await db.doc('${user.path}/${e.key}').get(from)).exists) {
      continue;
    }
    want[e.key] = swapUrls(e.value, swap);
  }
  // Cars last: until then the garage looks empty in the app.
  final order = want.keys.toList()
    ..sort((x, y) {
      int rank(String k) => RegExp(r'^garage/[^/]+$').hasMatch(k) ? 1 : 0;
      return rank(x).compareTo(rank(y));
    });
  var batch = db.batch();
  var inBatch = 0, weight = 0;
  n = 0;
  Future<void> send() async {
    if (inBatch == 0) return;
    await batch.commit().timeout(const Duration(minutes: 2));
    batch = db.batch();
    inBatch = weight = 0;
  }

  for (final k in order) {
    final size = jsonEncode(want[k]).length;
    // Firestore takes 500 writes and 10 MB at once.
    if (inBatch >= 300 || weight + size > 4000000) {
      await send();
      step?.call('Restoring record $n of ${order.length}', n / order.length);
    }
    batch.set(
      db.doc('${user.path}/$k'),
      decodeValue(want[k], user)! as Map<String, dynamic>,
    );
    inBatch++;
    weight += size;
    n++;
  }
  await send();

  step?.call('Checking every record…', null);
  final have = await readRecords(user, from: from);
  final wrong = [
    for (final e in want.entries)
      // The app may touch its own settings and rates while this runs.
      if (!e.key.startsWith('garageSettings/') &&
          !e.key.startsWith('rates/') &&
          _canon(have[e.key]) != _canon(e.value))
        e.key,
  ];
  if (wrong.isNotEmpty) {
    throw BackupError(
      '${wrong.length} of ${want.length} records did not come back the same '
      '(first: ${wrong.first}).',
    );
  }
  return (want.length, b.files.length);
}
