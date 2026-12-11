// v0.28.2: photos are stored at full quality (owner 2026-12-11).
import 'dart:typed_data';

import 'package:carprojects/photo_edit.dart';
import 'package:carprojects/photo_meta.dart';
import 'package:carprojects/photos.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  Uint8List camera(int w, int h) {
    final im = img.Image(width: w, height: h);
    img.fill(im, color: img.ColorRgb8(200, 30, 20));
    im.exif.exifIfd['DateTimeOriginal'] = '2024:03:09 08:00:00';
    return Uint8List.fromList(img.encodeJpg(im, quality: 97));
  }

  test('a camera JPEG is stored byte for byte, big and with its date', () {
    final jpg = camera(4000, 3000);
    final out = fullPicture(jpg);
    expect(identical(out, jpg), isTrue);
    expect(captureDate(out), '2024-03-09');
    final d = img.decodeJpg(out)!;
    expect((d.width, d.height), (4000, 3000));
  });

  test('a PNG is turned into a JPEG at its full size', () {
    final png = Uint8List.fromList(
      img.encodePng(img.Image(width: 2500, height: 1800)),
    );
    final out = fullPicture(png);
    expect(isJpeg(out), isTrue);
    final d = img.decodeJpg(out)!;
    expect((d.width, d.height), (2500, 1800));
  });

  test('the thumbnail stays a small square', () {
    final t = img.decodeJpg(thumbPicture(camera(1600, 900)))!;
    expect((t.width, t.height), (240, 240));
  });

  test('crop and rotate keeps full size and the date', () {
    final out = applyPhotoEdit(camera(3000, 2000), const PhotoEdit(turns: 1));
    final d = img.decodeJpg(out)!;
    expect((d.width, d.height), (2000, 3000));
    expect(captureDate(out), '2024-03-09');
  });
}
