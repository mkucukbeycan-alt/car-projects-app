// Pieces of the garage home screen: a car outline seen from above that
// holds the car's own photo and logo, and the concrete floor.
import 'package:material_ui/material_ui.dart';

import '../logos.dart';
import '../net_photo.dart';
import '../theme.dart';

/// A car seen from above, nose to the right, scaled to [s] (drawn on a
/// 300 × 140 grid).
Path carOutline(Size s) {
  final x = s.width / 300, y = s.height / 140;
  return Path()
    ..moveTo(30 * x, 22 * y)
    ..cubicTo(90 * x, 8 * y, 200 * x, 8 * y, 245 * x, 16 * y)
    ..cubicTo(282 * x, 22 * y, 296 * x, 45 * y, 297 * x, 70 * y)
    ..cubicTo(296 * x, 95 * y, 282 * x, 118 * y, 245 * x, 124 * y)
    ..cubicTo(200 * x, 132 * y, 90 * x, 132 * y, 30 * x, 118 * y)
    ..cubicTo(12 * x, 114 * y, 4 * x, 96 * y, 4 * x, 70 * y)
    ..cubicTo(4 * x, 44 * y, 12 * x, 26 * y, 30 * x, 22 * y)
    ..close();
}

/// Faint windscreen and rear window lines, so the shape reads as a car.
Path _glass(Size s) {
  final x = s.width / 300, y = s.height / 140;
  return Path()
    ..moveTo(178 * x, 28 * y)
    ..quadraticBezierTo(204 * x, 70 * y, 178 * x, 112 * y)
    ..moveTo(96 * x, 30 * y)
    ..quadraticBezierTo(80 * x, 70 * y, 96 * x, 110 * y);
}

class _OutlineClip extends CustomClipper<Path> {
  const _OutlineClip();
  @override
  Path getClip(Size size) => carOutline(size);
  @override
  bool shouldReclip(_OutlineClip old) => false;
}

class _OutlinePainter extends CustomPainter {
  final bool dashed;
  const _OutlinePainter({this.dashed = false});
  @override
  void paint(Canvas canvas, Size s) {
    final path = carOutline(s);
    if (dashed) {
      final p = Paint()
        ..color = PL.muted.withValues(alpha: .5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      for (final m in path.computeMetrics()) {
        for (var d = 0.0; d < m.length; d += 12) {
          canvas.drawPath(m.extractPath(d, d + 6), p);
        }
      }
      return;
    }
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawPath(
      _glass(s),
      line..color = Colors.white.withValues(alpha: .22),
    );
    final roof = Paint()
      ..color = Colors.white.withValues(alpha: .1)
      ..strokeWidth = 1;
    final x = s.width / 300, y = s.height / 140;
    canvas.drawLine(Offset(178 * x, 28 * y), Offset(96 * x, 30 * y), roof);
    canvas.drawLine(Offset(178 * x, 112 * y), Offset(96 * x, 110 * y), roof);
    canvas.drawPath(path, line..color = Colors.white.withValues(alpha: .3));
  }

  @override
  bool shouldRepaint(_OutlinePainter o) => o.dashed != dashed;
}

/// The car's photo inside its outline, with the brand logo on the bonnet.
/// With no photo the logo sits large on dark paint; [empty] is a free bay.
class CarShape extends StatelessWidget {
  final String photo;
  final Brand? logo;
  final bool empty;
  const CarShape({super.key, this.photo = '', this.logo, this.empty = false});

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 300 / 140,
    child: LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, box.maxHeight);
        if (empty) {
          return CustomPaint(
            painter: const _OutlinePainter(dashed: true),
            child: const Center(
              child: Icon(Icons.add, color: PL.muted, size: 28),
            ),
          );
        }
        return Stack(
          clipBehavior: Clip.none,
          children: [
            // Soft shadow on the floor.
            Positioned.fill(
              child: CustomPaint(painter: _ShadowPainter(carOutline(size))),
            ),
            Positioned.fill(
              child: ClipPath(
                clipper: const _OutlineClip(),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (photo.isNotEmpty)
                      NetPhoto(imageUrl: photo, fit: BoxFit.cover)
                    else
                      Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0xFF3A3F47), Color(0xFF1B1E23)],
                          ),
                        ),
                        alignment: Alignment.center,
                        child: logo == null
                            ? null
                            : Container(
                                width: size.width * .26,
                                height: size.height * .43,
                                padding: EdgeInsets.all(size.height * .04),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF4F5F7),
                                  borderRadius: BorderRadius.circular(
                                    size.height * .09,
                                  ),
                                ),
                                child: Image.asset(
                                  logo!.asset,
                                  fit: BoxFit.contain,
                                ),
                              ),
                      ),
                    // A little gloss across the roof.
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x22FFFFFF),
                            Color(0x00FFFFFF),
                            Color(0x33000000),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Positioned.fill(
              child: CustomPaint(painter: _OutlinePainter()),
            ),
            if (logo != null && photo.isNotEmpty)
              Positioned(
                right: size.width * .07,
                top: size.height / 2 - 15,
                child: LogoBadge(logo!, size: 30),
              ),
          ],
        );
      },
    ),
  );
}

class _ShadowPainter extends CustomPainter {
  final Path path;
  const _ShadowPainter(this.path);
  @override
  void paint(Canvas canvas, Size s) => canvas.drawPath(
    path.shift(const Offset(2, 5)),
    Paint()
      ..color = Colors.black.withValues(alpha: .6)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
  );
  @override
  bool shouldRepaint(_ShadowPainter o) => false;
}

/// Plain concrete with expansion joints and light falling from above.
class FloorPainter extends CustomPainter {
  const FloorPainter();
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(
      Offset.zero & s,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2E3136), Color(0xFF1A1C20)],
        ).createShader(Offset.zero & s),
    );
    final joint = Paint()
      ..color = Colors.white.withValues(alpha: .03)
      ..strokeWidth = 1;
    const step = 120.0;
    for (var x = step; x < s.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, s.height), joint);
    }
    for (var y = step; y < s.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(s.width, y), joint);
    }
  }

  @override
  bool shouldRepaint(FloorPainter o) => false;
}
