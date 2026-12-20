// The picture of a car standing in its bay on the garage home: a side view
// with no background. Bundled pictures for Mehmet's cars, or one he
// uploads (a PNG cut-out keeps its see-through background).
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as im;
import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'net_photo.dart';
import 'silhouettes.dart';

/// Car cut-outs that ship with the app: asset name and label.
const bundledBays = {
  'porsche_997': 'Porsche 997 Cabriolet (cut-out)',
  'mustang_ii': 'Mustang II Ghia, red (cut-out)',
  'mercedes_e200d': 'Mercedes-Benz E 200 d, black (cut-out)',
};

/// How a bundled cut-out stands in its bay: its width / height, where its
/// tyres touch the floor (share of the picture width, front then rear) and
/// optional nudges (size, and left/right and up/down as a share of the
/// space). [lengthMm] is the real car's length, so the garage can show
/// the cars to one scale. Pictures not listed here use the defaults.
class BayFit {
  final double aspect, front, rear, scale, dx, dy;
  final double? lengthMm;
  const BayFit(
    this.aspect, {
    this.lengthMm,
    this.front = .22,
    this.rear = .78,
    this.scale = 1,
    this.dx = 0,
    this.dy = 0,
  });
}

const bayFits = {
  // Real lengths (owner 2026-12-20: cars to scale): 997 Cabriolet
  // 4,435 mm; Mustang II 175.0 in = 4,445 mm; E-Class W213 saloon 4,923 mm.
  'porsche_997': BayFit(1200 / 374, front: .226, rear: .776, lengthMm: 4435),
  'mustang_ii': BayFit(575 / 178, front: .218, rear: .785, lengthMm: 4445),
  'mercedes_e200d': BayFit(1200 / 377, front: .179, rear: .802, lengthMm: 4923),
};

/// The longest bundled car fills its bay; the others are drawn to the
/// same millimetres per pixel.
final double _longestMm = bayFits.values
    .map((f) => f.lengthMm ?? 0)
    .reduce(math.max);
final double _narrowestAspect = bayFits.values
    .map((f) => f.aspect)
    .reduce(math.min);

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
  if ((s.contains('mercedes') || s.contains('benz')) &&
      RegExp(r'\be\s*200\s*d\b').hasMatch(s)) {
    return 'mercedes_e200d';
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
  // A photo cut-out always shows the car as photographed (owner
  // 2026-12-15); a chosen paint colour only tints the drawn body styles.
  final a = autoBay(c);
  if (a != null) return ('asset', a);
  return ('body', bodyStyleOf(c));
}

/// The car's side view, fitted to the bottom of the space given (drawn
/// body styles in the car's paint colour). With [shadows], a bundled photo
/// cut-out gets a dark contact shadow under each tyre. With [toScale],
/// bundled cut-outs are sized by the real car's length.
class BayPicture extends StatelessWidget {
  final Car car;
  final bool shadows, toScale;
  const BayPicture(
    this.car, {
    super.key,
    this.shadows = false,
    this.toScale = false,
  });

  @override
  Widget build(BuildContext context) {
    final (kind, name) = bayOf(car);
    if (kind == 'url') {
      final photo = NetPhoto(imageUrl: name, fit: BoxFit.contain);
      // An uploaded side view of a car we know the length of (the
      // Mustang II) is drawn to the same scale as the bundled cut-outs:
      // the longest car fills the space, this one in proportion.
      final len = bayFits[autoBay(car)]?.lengthMm;
      if (!toScale || len == null) return photo;
      return Transform.scale(
        scale: len / _longestMm,
        alignment: Alignment.bottomCenter,
        child: photo,
      );
    }
    final file = kind == 'body' ? 'body_$name' : name;
    // A drawn body style takes the recorded colour when no paint was
    // picked, so the drawing and the colour label agree (board, stage 1).
    // Cut-outs keep their own colours.
    final paint = car.paint ?? (kind == 'body' ? namedPaint(car.color) : null);
    final canPaint = kind == 'body';
    Widget img(String f) => Image.asset(
      bayAsset(f),
      fit: BoxFit.contain,
      alignment: Alignment.bottomCenter,
    );
    final fit = bayFits[name];
    if (kind == 'asset' && fit != null) {
      return _FittedCutOut(file, fit, shadows, toScale);
    }
    // UX-03: no maker's badge on the drawing; the logo stays on the
    // information cards (plaque, dossier header, car page).
    return Stack(
      fit: StackFit.expand,
      children: [
        img(file),
        if (paint != null && canPaint)
          ColorFiltered(
            colorFilter: ColorFilter.mode(Color(paint), BlendMode.modulate),
            child: img('${file}_paint'),
          ),
      ],
    );
  }
}

/// A bundled cut-out placed by its [BayFit]: as large as the space allows
/// without stretching, centred, tyres on the bottom edge.
class _FittedCutOut extends StatelessWidget {
  final String file;
  final BayFit fit;
  final bool shadows, toScale;
  const _FittedCutOut(this.file, this.fit, this.shadows, this.toScale);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final bw = box.maxWidth, bh = box.maxHeight;
      final len = fit.lengthMm;
      final w = toScale && len != null
          // The longest car as large as the space allows, the others in
          // proportion to their real length.
          ? math.min(bw, bh * _narrowestAspect) * len / _longestMm
          : (bw / bh > fit.aspect ? bh * fit.aspect : bw) * fit.scale;
      final h = w / fit.aspect;
      final left = (bw - w) / 2 + fit.dx * bw;
      final bottom = fit.dy * bh;
      // Where a tyre meets the floor: a wide soft shade and a tight,
      // nearly black contact patch.
      List<Widget> tyre(double at) => [
        Positioned(
          left: left + at * w - w * .11,
          width: w * .22,
          bottom: bottom - h * .06,
          height: h * .12,
          child: const SoftShadow(Color(0x99000000)),
        ),
        Positioned(
          left: left + at * w - w * .06,
          width: w * .12,
          bottom: bottom - h * .022,
          height: h * .05,
          child: const SoftShadow(Color(0xFA000000)),
        ),
      ];
      return Stack(
        clipBehavior: Clip.none,
        children: [
          if (shadows) ...[...tyre(fit.front), ...tyre(fit.rear)],
          Positioned(
            left: left,
            width: w,
            bottom: bottom,
            height: h,
            child: Image.asset(bayAsset(file), fit: BoxFit.fill),
          ),
        ],
      );
    },
  );
}

/// A blurred oval filling its box: shadows on the floor. (A radial
/// gradient would draw a circle in a wide box, not an oval.)
class SoftShadow extends StatelessWidget {
  final Color color;
  const SoftShadow(this.color, {super.key});
  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _OvalShadow(color));
}

class _OvalShadow extends CustomPainter {
  final Color color;
  const _OvalShadow(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final blur = size.shortestSide * .3;
    canvas.drawOval(
      (Offset.zero & size).deflate(blur),
      Paint()
        ..color = color
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
    );
  }

  @override
  bool shouldRepaint(_OvalShadow old) => old.color != color;
}

/// Shrinks to 1600 px wide, trims see-through edges, keeps it a PNG.
Uint8List _prepare(Uint8List bytes) {
  final src = im.decodeImage(bytes);
  if (src == null) throw const FormatException('Could not read this picture.');
  var o = im.bakeOrientation(src);
  if (o.hasAlpha) {
    final t = im.trim(o, mode: im.TrimMode.transparent);
    if (t.width > 10 && t.height > 10) o = t;
  }
  if (o.width > 1600) o = im.copyResize(o, width: 1600);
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
