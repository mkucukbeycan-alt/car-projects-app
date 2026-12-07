// When a photo was taken, read from the picture itself (Phase 4). The
// upload date stays in `tarih`; the capture date goes in `taken` and may
// be unknown (''): a photo uploaded today may show work from years ago.
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'hdate.dart';

/// "2025:07:14 10:22:01" (EXIF) → "2025-07-14"; '' if it is not a date.
String exifDate(String s) {
  final m = RegExp(r'^(\d{4})[:\-](\d{2})[:\-](\d{2})').firstMatch(s.trim());
  if (m == null) return '';
  final d = '${m[1]}-${m[2]}-${m[3]}';
  return precisionOf(d) == DatePrecision.day && !d.startsWith('0000') ? d : '';
}

/// The capture date stored in a JPEG's EXIF: DateTimeOriginal, else
/// DateTimeDigitized, else DateTime. '' when there is none (PNG, HEIC
/// converted without EXIF, screenshots, edited pictures).
String captureDate(Uint8List bytes) {
  try {
    final e = img.decodeJpgExif(bytes);
    if (e == null) return '';
    for (final v in [
      e.exifIfd[0x9003],
      e.exifIfd[0x9004],
      e.imageIfd[0x0132],
    ]) {
      final d = exifDate(v?.toString() ?? '');
      if (d.isNotEmpty) return d;
    }
  } catch (_) {
    // Not a JPEG, or a damaged EXIF block: the date stays unknown.
  }
  return '';
}
