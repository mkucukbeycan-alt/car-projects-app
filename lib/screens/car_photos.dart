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
          PopupMenuButton<String>(
            onSelected: (v) => v == 'undo'
                ? undoPhotoEdit(c, st, car, p)
                : replaceCarPhoto(c, st, car, p),
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'replace',
                child: Text('Replace with original'),
              ),
              if (p.edited)
                const PopupMenuItem(
                  value: 'undo',
                  child: Text('Undo crop and rotate'),
                ),
            ],
          ),
        ];
      },
    ),
  );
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
