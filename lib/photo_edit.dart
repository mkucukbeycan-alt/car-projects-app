// Crop and rotate a picture (owner 2026-12-10). The editor shows the
// picture as the phone or browser draws it (upright), turned and mirrored
// as asked; the crop is a box on that view, in fractions of its width and
// height. Applying it here turns the same steps into pixels.
import 'dart:typed_data';

import 'package:image/image.dart' as im;

/// What the owner asked for: quarter turns clockwise, mirrored left to
/// right after turning, and the part to keep (fractions 0..1 of the view).
class PhotoEdit {
  final int turns; // 0..3, clockwise
  final bool flip;
  final double left, top, width, height;
  const PhotoEdit({
    this.turns = 0,
    this.flip = false,
    this.left = 0,
    this.top = 0,
    this.width = 1,
    this.height = 1,
  });

  /// True when nothing would change: the picture is kept as it is.
  bool get isNone =>
      turns % 4 == 0 &&
      !flip &&
      left <= .001 &&
      top <= .001 &&
      width >= .999 &&
      height >= .999;
}

/// Turned clockwise by a quarter: the same part of the picture, where it
/// lands after the turn.
(double, double, double, double) turnBox(
  double l,
  double t,
  double w,
  double h,
) => (1 - t - h, l, h, w);

/// Mirrored left to right.
(double, double, double, double) flipBox(
  double l,
  double t,
  double w,
  double h,
) => (1 - l - w, t, w, h);

/// The picture upright, as it is drawn on screen. [shownW]/[shownH] is the
/// size the screen showed it at (0 when not known): if the screen did not
/// turn it by its EXIF orientation, neither do we, so the crop matches.
im.Image uprightOf(Uint8List bytes, {int shownW = 0, int shownH = 0}) {
  final src = im.decodeImage(bytes);
  if (src == null) throw const FormatException('Could not read this picture.');
  final baked = im.bakeOrientation(src);
  if (shownW > 0 &&
      shownH > 0 &&
      baked.width != src.width &&
      src.width == shownW &&
      src.height == shownH) {
    return src;
  }
  return baked;
}

/// Applies [e] to the picture and returns a JPEG. The capture date and the
/// rest of the EXIF block are kept (the orientation is reset, as the
/// pixels are now upright), so the photo still knows when it was taken.
Uint8List applyPhotoEdit(
  Uint8List bytes,
  PhotoEdit e, {
  int shownW = 0,
  int shownH = 0,
  int quality = 95, // full size, near lossless (owner 2026-12-11)
}) {
  final src = im.decodeImage(bytes);
  final exif = src == null ? null : im.ExifData.from(src.exif);
  var o = uprightOf(bytes, shownW: shownW, shownH: shownH);
  final q = e.turns % 4;
  if (q != 0) o = im.copyRotate(o, angle: 90 * q);
  if (e.flip) o = im.flipHorizontal(o);
  final x = (e.left * o.width).round().clamp(0, o.width - 1);
  final y = (e.top * o.height).round().clamp(0, o.height - 1);
  final w = (e.width * o.width).round().clamp(1, o.width - x);
  final h = (e.height * o.height).round().clamp(1, o.height - y);
  if (x != 0 || y != 0 || w != o.width || h != o.height) {
    o = im.copyCrop(o, x: x, y: y, width: w, height: h);
  }
  if (exif != null) {
    o.exif = exif;
    o.exif.imageIfd.orientation = null;
  }
  return im.encodeJpg(o, quality: quality);
}

/// [applyPhotoEdit] in one argument, for running off the screen's thread.
Uint8List applyPhotoEditJob((Uint8List, PhotoEdit, int, int) a) =>
    applyPhotoEdit(a.$1, a.$2, shownW: a.$3, shownH: a.$4);

/// A light copy of a photo for an AI chat (owner 2026-12-22: ten
/// full-size photos took too long to share and to upload): upright, the
/// longest side at most [maxSide] pixels, JPEG [quality]. A picture that
/// cannot be read is returned as it is.
Uint8List aiPhotoCopy(Uint8List bytes, {int maxSide = 1600, int quality = 80}) {
  im.Image o;
  try {
    o = uprightOf(bytes);
  } catch (_) {
    return bytes;
  }
  final long = o.width > o.height ? o.width : o.height;
  if (long > maxSide) {
    o = o.width >= o.height
        ? im.copyResize(
            o,
            width: maxSide,
            interpolation: im.Interpolation.average,
          )
        : im.copyResize(
            o,
            height: maxSide,
            interpolation: im.Interpolation.average,
          );
  } else if (bytes.length < 600 * 1024) {
    return bytes;
  }
  o.exif = im.ExifData();
  return im.encodeJpg(o, quality: quality);
}
