// A car's photos full screen, to swipe through, with crop and rotate
// (owner 2026-12-10). Editing a saved photo uploads the changed picture as
// a new file and keeps the first upload, so "Undo crop and rotate" puts
// the photo back as it was taken.
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart' show FieldValue;
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../models.dart';
import '../photo_editor.dart';
import '../photo_meta.dart';
import '../photo_viewer.dart';
import '../photos.dart';
import '../store.dart';
import '../widgets.dart';
import 'build_sheet.dart' show PhotoPage;

/// What the viewer says about a photo: its caption (or purpose), and when.
ViewerPhoto viewerPhotoOf(CarPhoto p) => ViewerPhoto(
  p.url,
  p.caption.isNotEmpty ? p.caption : p.role,
  subtitle: p.taken.isNotEmpty
      ? 'Taken ${fmtD(p.taken)}'
      : 'Uploaded ${fmtD(p.tarih)}',
);

/// Opens [photos] full screen at [index], to swipe through them. The list
/// follows the store: an edited photo shows its new picture, a deleted one
/// drops out.
Future<void> openCarPhotos(
  BuildContext context,
  Car car,
  List<CarPhoto> photos, {
  int index = 0,
  bool details = true,
}) {
  final ids = [for (final p in photos) p.id];
  List<CarPhoto> live(Store st) {
    final byId = {for (final p in st.photosOf(car.id)) p.id: p};
    return [for (final id in ids) ?byId[id]];
  }

  return openPage(
    context,
    PhotoViewerPage(
      index: index,
      photos: (c) => [for (final p in live(StoreScope.of(c))) viewerPhotoOf(p)],
      actions: (c, i) {
        final st = StoreScope.of(c);
        final list = live(st);
        if (i >= list.length) return const [];
        final p = list[i];
        return [
          IconButton(
            key: const ValueKey('photo-crop'),
            tooltip: 'Crop and rotate',
            icon: const Icon(Icons.crop_rotate),
            onPressed: () => editCarPhoto(c, st, car, p),
          ),
          if (details)
            IconButton(
              tooltip: 'Details',
              icon: const Icon(Icons.info_outline),
              onPressed: () => openPage(c, PhotoPage(car: car, photo: p)),
            ),
          // Undo sits out in the open when there is something to undo;
          // the full-quality original is under Details (owner 2026-12-12:
          // the three-dots menu had no use left).
          if (p.edited)
            IconButton(
              key: const ValueKey('photo-undo'),
              tooltip: 'Undo crop and rotate',
              icon: const Icon(Icons.undo),
              onPressed: () => undoPhotoEdit(c, st, car, p),
            ),
          // Delete without opening Details first (owner 2026-12-12).
          IconButton(
            key: const ValueKey('photo-delete'),
            tooltip: 'Delete photo',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => deleteCarPhoto(c, st, car, p),
          ),
        ];
      },
    ),
  );
}

/// Asks, then deletes [p]. Says what it is linked to, so a photo that
/// proves a part or a job is not lost by accident. Returns true when
/// deleted.
Future<bool> deleteCarPhoto(
  BuildContext context,
  Store st,
  Car car,
  CarPhoto p,
) => deleteCarPhotos(context, st, car, [p]);

/// Asks once, then deletes all of [ps] (v0.30.0: several picked in the
/// gallery). Returns true when deleted.
Future<bool> deleteCarPhotos(
  BuildContext context,
  Store st,
  Car car,
  List<CarPhoto> ps,
) async {
  if (ps.isEmpty) return false;
  final ids = {for (final p in ps) p.id};
  final jobs = st
      .jobsOf(car.id)
      .where((j) => j.photos.any(ids.contains))
      .length;
  final parts = {for (final p in ps) ...p.items}.length;
  final wishes = st
      .wishOf(car.id)
      .where((w) => w.photos.any(ids.contains))
      .length;
  final links = [
    if (parts > 0) parts == 1 ? '1 part' : '$parts parts',
    if (jobs > 0) jobs == 1 ? '1 Work done job' : '$jobs Work done jobs',
    if (wishes > 0) wishes == 1 ? '1 wishlist item' : '$wishes wishlist items',
  ];
  final one = ps.length == 1;
  if (!await confirm(
    context,
    one ? 'Delete this photo?' : 'Delete ${ps.length} photos?',
    links.isEmpty
        ? '${one ? 'It is' : 'They are'} removed from the car for good.'
        : '${one ? 'It is' : 'They are'} linked to ${links.join(' and ')}. '
              '${one ? 'It is' : 'They are'} removed from there too, for '
              'good.',
  )) {
    return false;
  }
  st.deletePhotos(car.id, ids.toList());
  return true;
}

/// The picture's bytes, read from storage. In the browser this needs the
/// storage bucket to allow it (CORS); the phone app always can.
Future<Uint8List> _download(String url) async {
  final b = await FirebaseStorage.instance
      .refFromURL(url)
      .getData(30 * 1024 * 1024)
      .timeout(const Duration(minutes: 1));
  if (b == null) throw StateError('empty file');
  return b;
}

/// Crops or turns a saved photo: the changed picture is uploaded as a new
/// file and the photo points to it; the first upload is kept for undo.
Future<void> editCarPhoto(
  BuildContext context,
  Store st,
  Car car,
  CarPhoto p,
) async {
  snack(context, 'Opening the photo…');
  final Uint8List bytes;
  try {
    bytes = await _download(p.url);
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    snack(
      context,
      kIsWeb
          ? 'The browser could not open this photo for editing (the photo '
                'store does not allow it yet). Crop and rotate it in the '
                'phone app.'
          : 'Could not open the photo: $e',
    );
    return;
  }
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  final out = await editPhoto(context, bytes, done: 'Save');
  if (out == null || identical(out, bytes) || !context.mounted) return;
  snack(context, 'Saving…');
  try {
    final (url, thumb) = await uploadCarPhoto(st.uid, car.id, out);
    st.updatePhoto(car.id, p.id, {
      'url': url,
      'thumb': thumb,
      // Only the first upload is kept: undo always goes back to it.
      if (!p.edited) 'orig': p.url,
      if (!p.edited) 'origThumb': p.thumb,
    });
    st.logChange(car.id, 'Cropped or turned ${_what(p)}', group: 'Photos');
    if (context.mounted) snack(context, 'Photo saved');
  } catch (e) {
    if (context.mounted) snack(context, 'Upload failed: $e');
  }
}

/// Swaps the stored picture for the original file, picked again from the
/// camera or gallery, uploaded at full quality (owner 2026-12-11: photos
/// saved before v0.28.2 were reduced to 1200 px). Everything said about the
/// photo stays: purpose, caption, notes, links to parts and records. The
/// taken date stays too; when the photo had none, it is read from the file.
Future<void> replaceCarPhoto(
  BuildContext context,
  Store st,
  Car car,
  CarPhoto p,
) async {
  final bytes = await pickPhoto(context);
  if (bytes == null || !context.mounted) return;
  snack(context, 'Uploading…');
  try {
    final taken = p.taken.isEmpty ? captureDate(bytes) : '';
    final (url, thumb) = await uploadCarPhoto(st.uid, car.id, bytes);
    st.updatePhoto(car.id, p.id, {
      'url': url,
      'thumb': thumb,
      // The new file is the photo's first upload now: nothing to undo to.
      'orig': FieldValue.delete(),
      'origThumb': FieldValue.delete(),
      if (taken.isNotEmpty) 'taken': taken,
    });
    st.logChange(
      car.id,
      'Replaced the picture of ${_what(p)}',
      group: 'Photos',
    );
    if (context.mounted) snack(context, 'Photo replaced');
  } catch (e) {
    if (context.mounted) snack(context, 'Upload failed: $e');
  }
}

/// Reads the taken date again from the photo's file (owner 2026-12-11).
/// Photos saved since v0.28.2 keep their camera data; older copies were
/// shrunk without it, so then the original is picked from the gallery and
/// only its date is read (the stored picture is not changed). Returns the
/// date, or null when none was found.
Future<String?> readTakenDate(BuildContext context, CarPhoto p) async {
  var d = '';
  snack(context, 'Reading the photo…');
  try {
    d = captureDate(await _download(p.orig.isNotEmpty ? p.orig : p.url));
  } catch (_) {
    // In the browser the photo store may not allow reading (CORS): fall
    // through to picking the original.
  }
  if (!context.mounted) return null;
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  if (d.isNotEmpty) {
    snack(context, 'Taken ${fmtD(d)}');
    return d;
  }
  if (!await confirm(
    context,
    'No date in the saved copy',
    'This photo was saved before the app kept camera data. Pick the same '
        'photo from your gallery and its date is read from there. The '
        'saved picture stays as it is (use Replace with original to swap '
        'it for the full-quality file).',
    ok: 'Pick the original',
  )) {
    return null;
  }
  if (!context.mounted) return null;
  final bytes = await pickPhoto(context, edit: false);
  if (bytes == null || !context.mounted) return null;
  d = captureDate(bytes);
  snack(
    context,
    d.isEmpty
        ? 'That file has no taken date either (screenshots and photos sent '
              'by messaging apps often have none). Pick the day by hand.'
        : 'Taken ${fmtD(d)}',
  );
  return d.isEmpty ? null : d;
}

/// Puts the photo back as first uploaded.
Future<void> undoPhotoEdit(
  BuildContext context,
  Store st,
  Car car,
  CarPhoto p,
) async {
  if (!p.edited) return;
  if (!await confirm(
    context,
    'Undo crop and rotate?',
    'The photo goes back to the picture as it was first uploaded.',
    ok: 'Undo',
  )) {
    return;
  }
  st.updatePhoto(car.id, p.id, {
    'url': p.orig,
    'thumb': p.origThumb.isEmpty ? p.thumb : p.origThumb,
    'orig': FieldValue.delete(),
    'origThumb': FieldValue.delete(),
  });
  st.logChange(car.id, 'Undid crop and rotate of ${_what(p)}', group: 'Photos');
}

String _what(CarPhoto p) =>
    p.caption.isEmpty ? 'a photo of ${fmtD(p.tarih)}' : 'photo "${p.caption}"';

/// Switches the photo lists of a part, a folder and a Work done between
/// newest first and oldest first (by when taken, else uploaded). The
/// choice is kept for the garage, so every such list follows it.
class PhotoOrderButton extends StatelessWidget {
  const PhotoOrderButton({super.key});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final old = st.photosOldestFirst;
    return TextButton.icon(
      key: const ValueKey('photo-order'),
      style: TextButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
      onPressed: () => st.setPhotosOldestFirst(!old),
      icon: Icon(old ? Icons.arrow_upward : Icons.arrow_downward, size: 18),
      label: Text(old ? 'Oldest first' : 'Newest first'),
    );
  }
}
