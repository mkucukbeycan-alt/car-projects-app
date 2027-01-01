// A backup folder on the computer, through the browser's File System Access
// API. The browser asks the owner for the folder and for leave to write.
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'backup.dart';

extension type _Dir._(JSObject _) implements JSObject {
  external String get name;
  external JSPromise<_Dir> getDirectoryHandle(String name, [JSObject options]);
  external JSPromise<_File> getFileHandle(String name, [JSObject options]);
  external _Names values();
}

extension type _Names._(JSObject _) implements JSObject {
  external JSPromise<_Next> next();
}

extension type _Next._(JSObject _) implements JSObject {
  external bool get done;
  external _Entry? get value;
}

extension type _Entry._(JSObject _) implements JSObject {
  external String get kind;
  external String get name;
}

extension type _File._(JSObject _) implements JSObject {
  external JSPromise<_Blob> getFile();
  external JSPromise<_Writer> createWritable();
}

extension type _Blob._(JSObject _) implements JSObject {
  external num get size;
  external JSPromise<JSArrayBuffer> arrayBuffer();
}

extension type _Writer._(JSObject _) implements JSObject {
  external JSPromise write(JSAny data);
  external JSPromise close();
  external JSPromise abort();
}

@JS('showDirectoryPicker')
external JSPromise<_Dir> _showDirectoryPicker([JSObject options]);

bool get canPickBackupFolder =>
    globalContext.hasProperty('showDirectoryPicker'.toJS).toDart;

String _errorName(Object e) {
  try {
    return ((e as JSObject)['name'] as JSString?)?.toDart ?? '';
  } catch (_) {
    return '';
  }
}

/// Null when he closes the browser's window without choosing.
Future<BackupFolder?> pickBackupFolder({required bool write}) async {
  try {
    final d = await _showDirectoryPicker(
      {'id': 'mks-garage-backup', 'mode': write ? 'readwrite' : 'read'}.jsify()!
          as JSObject,
    ).toDart;
    return WebBackupFolder(d);
  } catch (e) {
    if (_errorName(e) == 'AbortError') return null;
    throw BackupError('The browser did not open this folder: $e');
  }
}

class WebBackupFolder implements BackupFolder {
  final JSObject _root;
  WebBackupFolder(this._root);

  @override
  String get name => _Dir._(_root).name;

  @override
  Future<BackupFolder?> sub(String name, {bool create = false}) async {
    try {
      return WebBackupFolder(await _dir([name], create: create));
    } catch (e) {
      if (_errorName(e) == 'NotFoundError') return null;
      rethrow;
    }
  }

  static final _create = {'create': true}.jsify()! as JSObject;

  Future<_Dir> _dir(List<String> parts, {bool create = false}) async {
    var d = _Dir._(_root);
    for (final p in parts) {
      d =
          await (create
                  ? d.getDirectoryHandle(p, _create)
                  : d.getDirectoryHandle(p))
              .toDart;
    }
    return d;
  }

  Future<_Blob?> _open(String path) async {
    final parts = path.split('/');
    try {
      final d = await _dir(parts.sublist(0, parts.length - 1));
      final f = await d.getFileHandle(parts.last).toDart;
      return await f.getFile().toDart;
    } catch (e) {
      if (_errorName(e) == 'NotFoundError') return null;
      rethrow;
    }
  }

  @override
  Future<List<String>> names(String dir) async {
    final d = await _dir([if (dir.isNotEmpty) ...dir.split('/')]);
    final it = d.values();
    final out = <String>[];
    while (true) {
      final n = await it.next().toDart;
      if (n.done) return out;
      if (n.value?.kind == 'file') out.add(n.value!.name);
    }
  }

  @override
  Future<int?> size(String path) async => (await _open(path))?.size.toInt();

  @override
  Future<Uint8List> read(String path) async {
    final b = await _open(path);
    if (b == null) throw BackupError('The file $path is not in the folder.');
    return (await b.arrayBuffer().toDart).toDart.asUint8List();
  }

  /// The browser writes to a side file and puts it in place on close, so a
  /// stopped backup leaves no half file.
  @override
  Future<void> write(String path, Uint8List bytes) async {
    final parts = path.split('/');
    _Writer? w;
    try {
      final d = await _dir(parts.sublist(0, parts.length - 1), create: true);
      final f = await d.getFileHandle(parts.last, _create).toDart;
      w = await f.createWritable().toDart;
      await w.write(bytes.toJS).toDart;
      await w.close().toDart;
    } catch (e) {
      try {
        await w?.abort().toDart;
      } catch (_) {} // already closed by the error
      throw BackupError('$path could not be saved in the folder: $e');
    }
  }
}
