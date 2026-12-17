// Car photos: the picture at full quality and a 240 px thumbnail, uploaded to
// Firebase Storage under users/{uid}/cars/{carId}/.
import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show compute, kIsWeb;
import 'package:image/image.dart' as im;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'net_photo.dart';
import 'photo_editor.dart';
import 'theme.dart';

/// Largest file the photo store takes (storage.rules: 25 MB), less a margin.
const maxStoredBytes = 24 * 1024 * 1024;

/// True for a JPEG file (it starts with the FF D8 marker).
bool isJpeg(Uint8List b) => b.length > 3 && b[0] == 0xFF && b[1] == 0xD8;

/// The picture to store, at full quality (owner 2026-12-11: photos must
/// not lose quality). A JPEG is kept byte for byte, so its resolution,
/// sharpness and EXIF (taken date, orientation) stay exactly as the
/// camera made them. Anything else (PNG, WebP...) is turned into a JPEG
/// at its full size and near-lossless quality, as the app stores JPEGs.
/// A JPEG over the 25 MB storage limit is saved again at full size too.
Uint8List fullPicture(Uint8List bytes) {
  if (isJpeg(bytes) && bytes.length <= maxStoredBytes) return bytes;
  final src = im.decodeImage(bytes);
  if (src == null) throw const FormatException('Could not read this picture.');
  return im.encodeJpg(im.bakeOrientation(src), quality: 95);
}

/// The 240 px square thumbnail for lists, cropped from the middle.
Uint8List thumbPicture(Uint8List bytes) {
  final src = im.decodeImage(bytes);
  if (src == null) throw const FormatException('Could not read this picture.');
  final o = im.bakeOrientation(src);
  final side = o.width < o.height ? o.width : o.height;
  final sq = im.copyCrop(
    o,
    x: (o.width - side) ~/ 2,
    y: (o.height - side) ~/ 2,
    width: side,
    height: side,
  );
  return im.encodeJpg(im.copyResize(sq, width: 240), quality: 80);
}

(Uint8List, Uint8List) _prepare(Uint8List bytes) =>
    (fullPicture(bytes), thumbPicture(bytes));

/// Asks camera or gallery, offers crop and rotate, and returns the
/// picture's bytes, or null.
Future<Uint8List?> pickPhoto(
  BuildContext context, {
  bool camera = false,
  bool edit = true, // open crop and rotate before returning
}) async {
  final src = kIsWeb
      ? ImageSource.gallery
      : camera
      ? ImageSource.camera
      : await showModalBottomSheet<ImageSource>(
          context: context,
          showDragHandle: true,
          builder: (c) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.photo_camera_outlined),
                  title: const Text('Take a photo'),
                  onTap: () => Navigator.pop(c, ImageSource.camera),
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined),
                  title: const Text('Choose from gallery'),
                  onTap: () => Navigator.pop(c, ImageSource.gallery),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
  if (src == null) return null;
  final f = await ImagePicker().pickImage(source: src);
  if (f == null) return null;
  final bytes = await f.readAsBytes();
  if (!edit || !context.mounted) return bytes;
  // Crop and rotate before it is saved (owner 2026-12-10). "Use photo"
  // with no change keeps the picture exactly as it came.
  return editPhoto(context, bytes, done: 'Use photo');
}

/// Uploads a car photo; returns (picture URL, thumbnail URL).
Future<(String, String)> uploadCarPhoto(
  String uid,
  String carId,
  Uint8List bytes,
) async {
  final (big, small) = await compute(_prepare, bytes);
  final id = 'p${DateTime.now().millisecondsSinceEpoch}';
  final dir = FirebaseStorage.instance.ref('users/$uid/cars/$carId');
  final meta = SettableMetadata(contentType: 'image/jpeg');
  final a = dir.child('$id.jpg'), b = dir.child('${id}_t.jpg');
  await a.putData(big, meta).timeout(const Duration(minutes: 5));
  await b.putData(small, meta).timeout(const Duration(minutes: 1));
  return (await a.getDownloadURL(), await b.getDownloadURL());
}

/// Square car picture: the photo, else nothing but a placeholder icon.
class CarThumb extends StatelessWidget {
  final String url;
  final double size;
  const CarThumb(this.url, {super.key, this.size = 72});
  @override
  Widget build(BuildContext context) {
    final ph = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: PL.surface2,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PL.border),
      ),
      child: Icon(Icons.directions_car, color: PL.muted, size: size * .45),
    );
    if (url.isEmpty) return ph;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: NetPhoto(
        imageUrl: url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        placeholder: (_, _) => ph,
        errorWidget: (_, _, _) => ph,
      ),
    );
  }
}

/// Uploads a paper (PDF as it is, pictures kept sharp enough to read);
/// returns (file URL, thumbnail URL or '' for a PDF).
Future<(String, String)> uploadCarDoc(
  String uid,
  String carId,
  Uint8List bytes, {
  required bool pdf,
}) => _uploadPaper('users/$uid/cars/$carId/docs', bytes, pdf: pdf);

/// Stores a library file (manual, catalogue) in the garage library.
Future<(String, String)> uploadLibraryFile(
  String uid,
  Uint8List bytes, {
  required bool pdf,
}) => _uploadPaper('users/$uid/library', bytes, pdf: pdf);

Future<(String, String)> _uploadPaper(
  String path,
  Uint8List bytes, {
  required bool pdf,
}) async {
  if (!pdf) {
    final (page, thumb) = await compute(_prepare, bytes);
    final id = 'd${DateTime.now().millisecondsSinceEpoch}';
    final dir = FirebaseStorage.instance.ref(path);
    final meta = SettableMetadata(contentType: 'image/jpeg');
    final a = dir.child('$id.jpg'), b = dir.child('${id}_t.jpg');
    await a.putData(page, meta).timeout(const Duration(minutes: 5));
    await b.putData(thumb, meta).timeout(const Duration(minutes: 1));
    return (await a.getDownloadURL(), await b.getDownloadURL());
  }
  final id = 'd${DateTime.now().millisecondsSinceEpoch}';
  final a = FirebaseStorage.instance.ref('$path/$id.pdf');
  await a
      .putData(bytes, SettableMetadata(contentType: 'application/pdf'))
      .timeout(const Duration(minutes: 3));
  return (await a.getDownloadURL(), '');
}

/// Stores any other file for the garage library (a DWG drawing, a
/// spreadsheet) as it is, under library/files/, the one place the
/// storage rules accept every file type (owner 2026-12-17).
Future<String> uploadLibraryAnyFile(
  String uid,
  Uint8List bytes,
  String name,
  String mime,
) async {
  final id = 'f${DateTime.now().millisecondsSinceEpoch}';
  final safe = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');
  final a = FirebaseStorage.instance.ref('users/$uid/library/files/$id/$safe');
  await a
      .putData(bytes, SettableMetadata(contentType: mime))
      .timeout(const Duration(minutes: 5));
  return a.getDownloadURL();
}

/// A content type for a file name; unknown kinds are plain bytes.
String mimeFor(String name) {
  final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
  return switch (ext) {
    'pdf' => 'application/pdf',
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'dwg' => 'application/acad',
    'dxf' => 'application/dxf',
    'xlsx' =>
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'docx' =>
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'zip' => 'application/zip',
    'txt' => 'text/plain',
    _ => 'application/octet-stream',
  };
}

/// Picks several pictures from the gallery; returns their bytes.
Future<List<Uint8List>> pickPhotos() async {
  final fs = await ImagePicker().pickMultiImage();
  return [for (final f in fs) await f.readAsBytes()];
}
