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

/// Car cut-outs that ship with the app: asset name and label.
const bundledBays = {
  'porsche_997': 'Porsche 997 Cabriolet (cut-out)',
  'mustang_ii': 'Mustang II Ghia, black (cut-out)',
};

/// Cut-outs whose paint can be recoloured (they have a paint layer).
const _paintable = {'porsche_997'};

String bayAsset(String name) => 'assets/garage/$name.png';

/// The bundled cut-out that fits this car, if there is one.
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

/// What a car shows in its bay: ('asset', cut-out), ('body', style) or
/// ('url', its own uploaded side view).
(String, String) bayOf(Car c) {
  if (c.bay.startsWith('asset:')) {
    final n = c.bay.substring(6);
    if (bundledBays.containsKey(n)) return ('asset', n);
  } else if (c.bay.startsWith('body:')) {
    final n = c.bay.substring(5);
    if (bodyStyles.containsKey(n)) return ('body', n);
  } else if (c.bay.isNotEmpty) {
    return ('url', c.bay);
  }
  final a = autoBay(c);
  // A cut-out that can't be repainted gives way to a body style once the
  // car has a colour of its own.
  if (a != null && (c.paint == null || _paintable.contains(a))) {
    return ('asset', a);
  }
  return ('body', bodyStyleOf(c));
}

/// The car's side view, fitted to the bottom of the space given, in its
/// paint colour where the picture allows it.
class BayPicture extends StatelessWidget {
  final Car car;
  const BayPicture(this.car, {super.key});

  @override
  Widget build(BuildContext context) {
    final (kind, name) = bayOf(car);
    if (kind == 'url') {
      return NetPhoto(imageUrl: name, fit: BoxFit.contain);
    }
    final file = kind == 'body' ? 'body_$name' : name;
    final paint = car.paint;
    final canPaint = kind == 'body' || _paintable.contains(name);
    Widget img(String f) => Image.asset(
      bayAsset(f),
      fit: BoxFit.contain,
      alignment: Alignment.bottomCenter,
    );
    final brand = kind == 'body' ? Logos.forCar(car.logo, car.make) : null;
    return LayoutBuilder(
      builder: (context, box) => Stack(
        fit: StackFit.expand,
        children: [
          img(file),
          if (paint != null && canPaint)
            ColorFiltered(
              colorFilter: ColorFilter.mode(Color(paint), BlendMode.modulate),
              child: img('${file}_paint'),
            ),
          // Logo mode: the maker's badge on the door of a body style.
          if (brand != null)
            Positioned(
              left: box.maxWidth / 2 - box.maxHeight * .07,
              bottom: box.maxHeight * .3,
              child: LogoBadge(brand, size: box.maxHeight * .14),
            ),
        ],
      ),
    );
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
