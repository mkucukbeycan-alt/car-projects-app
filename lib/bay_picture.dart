// The picture of a car standing in its bay on the garage home: a side view
// with no background. Bundled pictures for Mehmet's two cars, or one he
// uploads (a PNG cut-out keeps its see-through background).
import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as im;
import 'package:material_ui/material_ui.dart';

import 'logos.dart';
import 'models.dart';
import 'net_photo.dart';
import 'silhouettes.dart';

/// Side views that ship with the app: asset name and label.
const bundledBays = {
  'porsche_997': 'Porsche 997 Cabriolet, green',
  'mustang_ii': 'Mustang II Ghia, black',
};

String bayAsset(String name) => 'assets/garage/$name.png';

/// The bundled picture that fits this car, if there is one.
String? autoBay(Car c) {
  final s = '${c.make} ${c.model} ${c.name}'.toLowerCase();
  if (s.contains('porsche') && s.contains('997')) return 'porsche_997';
  if (s.contains('mustang') &&
      (RegExp(r'\bii\b|mustang\s*2\b').hasMatch(s) ||
          (c.year != null && c.year! >= 1974 && c.year! <= 1978))) {
    return 'mustang_ii';
  }
  return null;
}

/// What a car shows in its bay: ('asset', name), ('url', link), or
/// ('photo', cover photo link) as the last resort, or null.
(String, String)? bayOf(Car c) {
  if (c.bay.startsWith('asset:')) {
    final n = c.bay.substring(6);
    if (bundledBays.containsKey(n)) return ('asset', n);
  } else if (c.bay.isNotEmpty) {
    return ('url', c.bay);
  }
  final a = autoBay(c);
  if (a != null) return ('asset', a);
  if (c.photo.isNotEmpty) return ('photo', c.photo);
  return null;
}

/// The car's side view, fitted inside the space given.
class BayPicture extends StatelessWidget {
  final Car car;
  const BayPicture(this.car, {super.key});

  @override
  Widget build(BuildContext context) {
    final b = bayOf(car);
    if (b == null) return CarOutline(car);
    return switch (b.$1) {
      'asset' => Image.asset(
        bayAsset(b.$2),
        fit: BoxFit.contain,
        alignment: Alignment.bottomCenter,
      ),
      'url' => NetPhoto(imageUrl: b.$2, fit: BoxFit.contain),
      // An ordinary photo with its background: a framed print in the bay.
      _ => Align(
        alignment: Alignment.bottomCenter,
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              boxShadow: const [
                BoxShadow(color: Colors.black54, blurRadius: 14),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: NetPhoto(imageUrl: b.$2, fit: BoxFit.cover),
            ),
          ),
        ),
      ),
    };
  }
}

/// Shrinks to 1400 px wide, trims see-through edges, keeps it a PNG.
Uint8List _prepare(Uint8List bytes) {
  final src = im.decodeImage(bytes);
  if (src == null) throw const FormatException('Could not read this picture.');
  var o = im.bakeOrientation(src);
  if (o.hasAlpha) {
    final t = im.trim(o, mode: im.TrimMode.transparent);
    if (t.width > 10 && t.height > 10) o = t;
  }
  if (o.width > 1400) o = im.copyResize(o, width: 1400);
  return im.encodePng(o, level: 6);
}

/// Uploads a bay picture; returns its URL.
Future<String> uploadBayPicture(
  String uid,
  String carId,
  Uint8List bytes,
) async {
  final png = await compute(_prepare, bytes);
  final ref = FirebaseStorage.instance.ref(
    'users/$uid/cars/$carId/bay${DateTime.now().millisecondsSinceEpoch}.png',
  );
  await ref
      .putData(png, SettableMetadata(contentType: 'image/png'))
      .timeout(const Duration(minutes: 2));
  return ref.getDownloadURL();
}

/// Logo mode: the outline of the car's body style with its brand logo.
class CarOutline extends StatelessWidget {
  final Car car;
  const CarOutline(this.car, {super.key});
  @override
  Widget build(BuildContext context) {
    final style = bodyStyleOf(car);
    final brand = Logos.forCar(car.logo, car.make);
    return Align(
      alignment: Alignment.bottomCenter,
      child: AspectRatio(
        aspectRatio: silhouetteAspect(style),
        child: LayoutBuilder(
          builder: (context, box) => Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(painter: SilhouettePainter(style)),
              ),
              if (brand != null)
                Positioned(
                  left: box.maxWidth * .44,
                  top: box.maxHeight * .42,
                  width: box.maxHeight * .34,
                  height: box.maxHeight * .34,
                  child: LogoBadge(brand, size: box.maxHeight * .34),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
