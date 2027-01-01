// The backup's line to Firebase Storage (lib/backup.dart).
import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'backup.dart';
import 'car_files.dart';

class FirebaseBackupFiles implements BackupFiles {
  final FirebaseStorage storage;
  FirebaseBackupFiles([FirebaseStorage? s])
    : storage = s ?? FirebaseStorage.instance;

  @override
  Future<List<String>> list(String folder) =>
      FirebaseFileStore(storage).listAll(folder);

  @override
  Future<StoredFile> info(String path) async {
    final m = await storage
        .ref(path)
        .getMetadata()
        .timeout(const Duration(seconds: 60));
    return StoredFile(
      m.size ?? 0,
      m.md5Hash ?? '',
      m.contentType ?? 'application/octet-stream',
    );
  }

  @override
  Future<Uint8List> read(String path) async {
    try {
      final b = await storage
          .ref(path)
          .getData(40 * 1024 * 1024)
          .timeout(const Duration(minutes: 5));
      if (b == null) throw BackupError('The file $path is empty.');
      return b;
    } on FirebaseException catch (e) {
      // What a browser gives when the storage does not let it read files.
      if (kIsWeb && (e.code == 'unknown' || e.code == 'retry-limit-exceeded')) {
        throw const BackupError(
          'The browser could not read the stored photos. Check the '
          'connection. If this is the first backup, the one-time setting for '
          'it is still to do: README, "Full backup".',
        );
      }
      rethrow;
    }
  }

  @override
  Future<String> write(String path, Uint8List bytes, String type) async {
    final r = storage.ref(path);
    await r
        .putData(bytes, SettableMetadata(contentType: type))
        .timeout(const Duration(minutes: 5));
    return r.getDownloadURL();
  }
}
