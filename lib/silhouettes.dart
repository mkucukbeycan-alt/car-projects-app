// Side-view outlines for cars with no picture yet, in nine body styles. All
// face left and stand on the same wheel baseline; drawn in any colour.
import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'silhouette_data.dart';

const bodyStyles = {
  'classic': 'Classic coupe',
  'sports': 'Sports car',
  'cabriolet': 'Cabriolet',
  'sedan': 'Sedan',
  'hatchback': 'Hatchback',
  'suv': 'SUV',
  'pickup': 'Pickup',
  'truck': 'Truck',
  'wagon': 'Station wagon',
};

/// A good guess at a car's body style from its name, model and year.
String bodyStyleOf(Car c) {
  final s = '${c.name} ${c.make} ${c.model} '
          '${c.spec.where((l) => l.key == 'Body').map((l) => '${l.now} ${l.factory}').join(' ')}'
      .toLowerCase();
  bool has(String re) => RegExp(re).hasMatch(s);
  if (has(r'cabrio|convertible|spyder|spider|roadster|targa')) {
    return 'cabriolet';
  }
  if (has(r'pick-?up|hilux|ranger|f-?150|amarok|navara')) return 'pickup';
  if (has(r'truck|lorry|van\b')) return 'truck';
  if (has(r'wagon|estate|kombi|touring|avant|variant')) return 'wagon';
  if (has(r'suv|4x4|jeep|land ?cruiser|cayenne|range rover|x5|g-?class')) {
    return 'suv';
  }
  if (has(r'hatch|golf|polo|corsa|fiesta|clio|civic')) return 'hatchback';
  if (has(r'sedan|saloon|limousine')) return 'sedan';
  if ((c.year ?? 2000) < 1985) return 'classic';
  if (has(r'911|99[1-7]|cayman|boxster|ferrari|lamborghini|corvette|gt\b')) {
    return 'sports';
  }
  return 'sedan';
}

final _paths = <String, Path>{};

/// The outline's shapes as one even-odd path, in its own pixel box.
Path silhouettePath(String style) => _paths.putIfAbsent(style, () {
  final (_, _, shapes) = silhouetteData[style] ?? silhouetteData['sedan']!;
  final p = Path()..fillType = PathFillType.evenOdd;
  for (final d in shapes) {
    p.moveTo(d[1], d[2]);
    var i = 3;
    while (i < d.length) {
      if (d[i] == 1) {
        p.lineTo(d[i + 1], d[i + 2]);
        p.lineTo(d[i + 3], d[i + 4]);
        i += 5;
      } else {
        p.cubicTo(d[i + 1], d[i + 2], d[i + 3], d[i + 4], d[i + 5], d[i + 6]);
        i += 7;
      }
    }
    p.close();
  }
  return p;
});

/// Width over height of an outline.
double silhouetteAspect(String style) {
  final (w, h, _) = silhouetteData[style] ?? silhouetteData['sedan']!;
  return w / h;
}

/// Draws an outline fitted to the bottom centre of the space.
class SilhouettePainter extends CustomPainter {
  final String style;
  final Color color;
  const SilhouettePainter(this.style, {this.color = const Color(0xFFD5D8DA)});

  @override
  void paint(Canvas canvas, Size size) {
    final (w, h, _) = silhouetteData[style] ?? silhouetteData['sedan']!;
    final k = (size.width / w) < (size.height / h)
        ? size.width / w
        : size.height / h;
    canvas.save();
    canvas.translate((size.width - w * k) / 2, size.height - h * k);
    canvas.scale(k);
    canvas.drawPath(silhouettePath(style), Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(SilhouettePainter old) =>
      old.style != style || old.color != color;
}
