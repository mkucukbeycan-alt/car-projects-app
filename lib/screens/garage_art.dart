// Drawings for the garage home screen: cars seen from above, shelves along
// the back wall, the workbench and the floor. All plain painters, so they
// scale with the screen and need no image files.
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// A car's paint from the colour written on it ("Black", "BRC metallic").
Color paintOf(String color) {
  final c = color.toLowerCase();
  bool has(String s) => c.contains(s);
  if (has('black') || has('siyah')) return const Color(0xFF1B1D21);
  if (has('white') || has('beyaz')) return const Color(0xFFE9ECEF);
  if (has('red') || has('kırmızı')) return const Color(0xFFB3150F);
  if (has('blue') || has('mavi')) return const Color(0xFF2B5DA8);
  if (has('green') || has('yeşil')) return const Color(0xFF2F6B45);
  if (has('yellow') || has('sarı')) return const Color(0xFFE6B422);
  if (has('orange') || has('turuncu')) return const Color(0xFFD9661F);
  if (has('brown') || has('kahve')) return const Color(0xFF5B3A24);
  if (has('gold') || has('bronze')) return const Color(0xFFB08D57);
  return const Color(0xFFA9B4C0); // silver, grey, metallic, unknown
}

/// A car from above, nose up. [classic] cars are longer and squarer.
class TopCarPainter extends CustomPainter {
  final Color colour;
  final bool classic;
  const TopCarPainter(this.colour, {this.classic = false});

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final dark = colour.computeLuminance() < .2;
    final body = Paint()
      ..shader = LinearGradient(
        colors: [
          Color.lerp(colour, Colors.black, .35)!,
          Color.lerp(colour, Colors.white, dark ? .22 : .35)!,
          Color.lerp(colour, Colors.black, .35)!,
        ],
      ).createShader(Offset.zero & s);
    final tyre = Paint()..color = const Color(0xFF0A0A0A);
    final glass = Paint()
      ..color = dark ? const Color(0xFF59606A) : const Color(0xFF1F2733);
    // Shadow.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * .02, h * .02, w * .98, h),
        Radius.circular(w * .3),
      ),
      Paint()
        ..color = Colors.black54
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    // Tyres.
    for (final y in [h * .13, h * .70]) {
      for (final x in [-w * .06, w * .9]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w * .16, h * .16),
            const Radius.circular(3),
          ),
          tyre,
        );
      }
    }
    final r = classic ? w * .08 : w * .3;
    final shape = RRect.fromRectAndCorners(
      Rect.fromLTWH(0, 0, w, h),
      topLeft: Radius.elliptical(r, r * 1.2),
      topRight: Radius.elliptical(r, r * 1.2),
      bottomLeft: Radius.elliptical(r * .8, r),
      bottomRight: Radius.elliptical(r * .8, r),
    );
    canvas.drawRRect(shape, body);
    if (classic) {
      // Long bonnet with a centre line, chrome bumpers.
      final chrome = Paint()..color = const Color(0xFFCBD5E1);
      canvas.drawRect(
        Rect.fromLTWH(-w * .02, -h * .01, w * 1.04, h * .02),
        chrome,
      );
      canvas.drawRect(
        Rect.fromLTWH(-w * .02, h * .99, w * 1.04, h * .02),
        chrome,
      );
      canvas.drawLine(
        Offset(w / 2, h * .04),
        Offset(w / 2, h * .3),
        Paint()
          ..color = Colors.white24
          ..strokeWidth = 1.5,
      );
    } else {
      // Round headlights.
      final lamp = Paint()..color = const Color(0xFFFEF9C3);
      canvas.drawOval(Rect.fromLTWH(w * .05, h * .03, w * .22, h * .06), lamp);
      canvas.drawOval(Rect.fromLTWH(w * .73, h * .03, w * .22, h * .06), lamp);
    }
    // Windscreen, roof, rear window.
    final top = classic ? h * .36 : h * .32;
    canvas.drawPath(
      Path()
        ..moveTo(w * .1, top + h * .08)
        ..quadraticBezierTo(w * .5, top - h * .02, w * .9, top + h * .08)
        ..lineTo(w * .84, top + h * .17)
        ..lineTo(w * .16, top + h * .17)
        ..close(),
      glass,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * .15, top + h * .18, w * .7, h * .2),
        const Radius.circular(4),
      ),
      Paint()..color = Color.lerp(colour, Colors.black, .15)!,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w * .16, top + h * .39)
        ..lineTo(w * .84, top + h * .39)
        ..lineTo(w * .9, top + h * .48)
        ..quadraticBezierTo(w * .5, top + h * .53, w * .1, top + h * .48)
        ..close(),
      glass,
    );
    // Tail lights.
    final tail = Paint()..color = const Color(0xFFDC2626);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * .06, h * .93, w * .2, h * .03),
        const Radius.circular(2),
      ),
      tail,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * .74, h * .93, w * .2, h * .03),
        const Radius.circular(2),
      ),
      tail,
    );
  }

  @override
  bool shouldRepaint(TopCarPainter o) =>
      o.colour != colour || o.classic != classic;
}

enum ShelfKind { parts, tools, library }

/// A shelf unit on the back wall, seen from the front.
class ShelfPainter extends CustomPainter {
  final ShelfKind kind;
  const ShelfPainter(this.kind);

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final frame = Paint()
      ..color = const Color(0xFF6B7280)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    void box(double x, double y, double bw, double bh, int c) =>
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * x, h * y, w * bw, h * bh),
            const Radius.circular(2),
          ),
          Paint()..color = Color(c),
        );
    switch (kind) {
      case ShelfKind.parts:
        canvas.drawRect(Rect.fromLTWH(1, 1, w - 2, h - 2), frame);
        canvas.drawLine(Offset(0, h * .5), Offset(w, h * .5), frame);
        box(.07, .12, .22, .36, 0xFFC2410C);
        box(.32, .2, .18, .28, 0xFF1D4ED8);
        box(.54, .08, .38, .40, 0xFFA16207);
        box(.07, .62, .3, .36, 0xFF525252);
        canvas.drawCircle(
          Offset(w * .48, h * .8),
          h * .16,
          Paint()..color = Colors.black,
        );
        box(.64, .6, .28, .38, 0xFFE10600);
      case ShelfKind.tools:
        canvas.drawRect(
          Offset.zero & s,
          Paint()..color = const Color(0xFF8B6B47),
        );
        final hole = Paint()..color = const Color(0xFF5A4330);
        for (var x = 6.0; x < w; x += 12) {
          for (var y = 6.0; y < h; y += 12) {
            canvas.drawCircle(Offset(x, y), 1.3, hole);
          }
        }
        final steel = Paint()
          ..color = const Color(0xFFD1D5DB)
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round;
        for (final x in [.12, .26, .4]) {
          canvas.drawLine(
            Offset(w * x, h * .15),
            Offset(w * x, h * (.6 + x / 2)),
            steel,
          );
        }
        box(.55, .12, .1, .5, 0xFFE10600);
        box(.72, .12, .12, .4, 0xFFFACC15);
        canvas.drawCircle(
          Offset(w * .78, h * .78),
          h * .12,
          Paint()
            ..color = const Color(0xFF9CA3AF)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3,
        );
      case ShelfKind.library:
        canvas.drawRect(Rect.fromLTWH(1, 1, w - 2, h - 2), frame);
        canvas.drawLine(Offset(0, h * .55), Offset(w, h * .55), frame);
        final books = [
          0xFFB91C1C, 0xFF1E3A8A, 0xFFCA8A04, 0xFF14532D, //
          0xFFE5E7EB, 0xFF7C2D12, 0xFF334155,
        ];
        var x = .06;
        for (var i = 0; i < books.length && x < .9; i++) {
          final bw = .08 + (i % 3) * .02;
          final bh = .32 + (i % 2) * .1;
          box(x, .53 - bh, bw, bh, books[i]);
          x += bw + .015;
        }
        box(.08, .64, .16, .32, 0xFFF5F5F4);
        box(.3, .68, .16, .28, 0xFF0EA5E9);
        box(.55, .72, .3, .24, 0xFF78350F);
    }
  }

  @override
  bool shouldRepaint(ShelfPainter o) => o.kind != kind;
}

/// The workbench, from above: wood top, a vice and some tools.
class BenchPainter extends CustomPainter {
  const BenchPainter();
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(4)),
      Paint()..color = const Color(0xFF6B5033),
    );
    final grain = Paint()
      ..color = Colors.black12
      ..strokeWidth = 1;
    for (var y = 6.0; y < h; y += 7) {
      canvas.drawLine(Offset(4, y), Offset(w - 4, y), grain);
    }
    canvas.drawCircle(
      Offset(w * .17, h * .5),
      h * .22,
      Paint()..color = const Color(0xFF6B7280),
    );
    canvas.drawRect(
      Rect.fromLTWH(w * .36, h * .22, w * .5, h * .15),
      Paint()..color = const Color(0xFF9CA3AF),
    );
    canvas.drawRect(
      Rect.fromLTWH(w * .36, h * .55, w * .34, h * .15),
      Paint()..color = const Color(0xFFE10600),
    );
  }

  @override
  bool shouldRepaint(BenchPainter o) => false;
}

/// Concrete floor with expansion joints and a soft light pool per bay.
class FloorPainter extends CustomPainter {
  const FloorPainter();
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(
      Offset.zero & s,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0, -.3),
          radius: 1.1,
          colors: [Color(0xFF3A3D42), Color(0xFF1C1E21)],
        ).createShader(Offset.zero & s),
    );
    final joint = Paint()
      ..color = Colors.white.withValues(alpha: .035)
      ..strokeWidth = 1;
    const step = 96.0;
    for (var x = 0.0; x < s.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, s.height), joint);
    }
    for (var y = 0.0; y < s.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(s.width, y), joint);
    }
    // A few oil stains, always in the same place.
    final rnd = math.Random(7);
    for (var i = 0; i < 5; i++) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(
            rnd.nextDouble() * s.width,
            rnd.nextDouble() * s.height,
          ),
          width: 18 + rnd.nextDouble() * 20,
          height: 10 + rnd.nextDouble() * 10,
        ),
        Paint()
          ..color = Colors.black.withValues(alpha: .12)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
    }
  }

  @override
  bool shouldRepaint(FloorPainter o) => false;
}
