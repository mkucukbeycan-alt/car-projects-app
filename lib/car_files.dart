// Files a car owns in Firebase Storage, and removing them when the car is
// deleted (audit DEF-01 / RSK-04).
//
// Every upload for a car goes under users/{uid}/cars/{carId}/: photos,
// thumbnails, the bay picture, spec sheets and papers (docs/). Library files
// live under users/{uid}/library/ and are shared by all cars, so they are
// never removed with a car. Links to other websites are never touched.
import 'package:firebase_storage/firebase_storage.dart';

import 'sync.dart';

export 'sync.dart' show SyncState;

/// The little of Firebase Storage that car deletion needs, so it can be
/// tested without a server.
abstract class FileStore {
  /// Full paths of every file under [folder], sub-folders included.
  Future<List<String>> listAll(String folder);

  /// Removes one file. A file that is already gone counts as removed.
  Future<void> delete(String path);

  /// The storage path of a download URL, or null when the URL is not a
  /// file in this app's storage (an external link, an asset, empty).
  String? pathOf(String url);
}

class FirebaseFileStore implements FileStore {
  final FirebaseStorage storage;
  FirebaseFileStore([FirebaseStorage? s])
    : storage = s ?? FirebaseStorage.instance;

  @override
  Future<List<String>> listAll(String folder) async {
    final out = <String>[];
    Future<void> walk(Reference r) async {
      final l = await r.listAll().timeout(const Duration(seconds: 30));
      out.addAll(l.items.map((i) => i.fullPath));
      for (final p in l.prefixes) {
        await walk(p);
      }
    }

    await walk(storage.ref(folder));
    return out;
  }

  @override
  Future<void> delete(String path) async {
    try {
      await storage.ref(path).delete().timeout(const Duration(seconds: 30));
    } on FirebaseException catch (e) {
      if (e.code != 'object-not-found') rethrow;
    }
  }

  @override
  String? pathOf(String url) {
    if (!url.startsWith('https://') && !url.startsWith('gs://')) return null;
    try {
      return storage.refFromURL(url).fullPath;
    } catch (_) {
      return null;
    }
  }
}

/// The folder that holds a car's files.
String carFolder(String uid, String carId) => 'users/$uid/cars/$carId';

/// Which files to remove for a deleted car: everything found in its own
/// folder, plus files its records point to inside that folder (in case the
/// listing missed them), except any file another record still uses. Paths
/// outside the folder are never returned.
List<String> carFilesToDelete({
  required String folder,
  required Iterable<String> listed,
  required Iterable<String> referenced,
  required Set<String> usedElsewhere,
}) {
  final prefix = '$folder/';
  final out = <String>{
    for (final p in [...listed, ...referenced])
      if (p.startsWith(prefix) && !usedElsewhere.contains(p)) p,
  };
  return out.toList()..sort();
}

/// Removes a deleted car's files (see [carFilesToDelete]), one by one so
/// one failure does not stop the rest. Returns how many were removed and
/// which are left. When the folder cannot be listed (offline, no
/// permission), only the files the records name are tried and the folder
/// itself is reported as left, so a retry lists it again.
Future<(int, List<String>)> removeCarFiles(
  FileStore fs, {
  required String folder,
  List<String> referenced = const [],
  Set<String> usedElsewhere = const {},
}) async {
  var listed = <String>[];
  var listFailed = false;
  try {
    listed = await fs.listAll(folder);
  } catch (_) {
    listFailed = true;
  }
  final todo = carFilesToDelete(
    folder: folder,
    listed: listed,
    referenced: referenced,
    usedElsewhere: usedElsewhere,
  );
  var removed = 0;
  final left = <String>[];
  for (final p in todo) {
    try {
      await fs.delete(p);
      removed++;
    } catch (_) {
      left.add(p);
    }
  }
  if (listFailed && left.isEmpty) left.add('$folder/');
  return (removed, left);
}

/// How deleting a car went.
class DeleteOutcome {
  /// Whether the server confirmed the record deletion, it is saved on this
  /// device and waiting to sync, or it failed. A failed deletion of a car
  /// with more than 400 records may have deleted part of them: see
  /// [batchesDone] (audit IV-03).
  final SyncState records;

  /// Write batches of the deletion the server confirmed, of [batches].
  /// When the deletion failed with [batchesDone] > 0 it stopped part way:
  /// deleting the car again finishes it.
  final int batchesDone, batches;
  final int recordCount;
  final int filesRemoved;

  /// Files that could not be removed. They stay in storage; deleting again
  /// with [Store.cleanupCarFiles] retries them.
  final List<String> filesLeft;
  final Object? error;

  /// Why no file was removed yet (audit ARC-05/12): the deletion is not
  /// confirmed by the server, or the server could not be asked which files
  /// other records use. '' when the cleanup ran. The files stay; Settings
  /// › Data checks › Past runs › Clean up files retries.
  final String filesKept;
  const DeleteOutcome(
    this.records, {
    this.recordCount = 0,
    this.filesRemoved = 0,
    this.filesLeft = const [],
    this.error,
    this.filesKept = '',
    this.batchesDone = 0,
    this.batches = 0,
  });

  /// The deletion failed after some of it was saved on the server.
  bool get partial => records == SyncState.failed && batchesDone > 0;

  /// About how many records were deleted when it stopped part way (each
  /// batch holds 400).
  int get partlyDeleted =>
      partial ? (batchesDone * 400).clamp(0, recordCount) : 0;

  bool get complete =>
      records != SyncState.failed && filesLeft.isEmpty && filesKept.isEmpty;
}
