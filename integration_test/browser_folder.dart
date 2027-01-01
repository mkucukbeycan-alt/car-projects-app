// Test-only: a folder in the browser's own private storage, which has the same
// interface as one picked on the computer.
import 'dart:js_interop';

import 'package:carprojects/backup.dart';
import 'package:carprojects/backup_folder_web.dart';

extension type _Root._(JSObject _) implements JSObject {
  external JSPromise<JSObject> getDirectoryHandle(String n, JSObject o);
}

@JS('navigator.storage.getDirectory')
external JSPromise<_Root> _root();

Future<BackupFolder> browserFolder(String name) async => WebBackupFolder(
  await (await _root().toDart)
      .getDirectoryHandle(name, {'create': true}.jsify()! as JSObject)
      .toDart,
);
