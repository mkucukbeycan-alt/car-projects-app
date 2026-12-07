// The official MK's Garage branding: the main logo and the app icon, used
// as supplied (never stretched or cropped).
import 'package:material_ui/material_ui.dart';

/// The main logo, its edges faded so it sits on the garage wall.
class BrandLogo extends StatelessWidget {
  final bool fade;
  const BrandLogo({super.key, this.fade = true});

  @override
  Widget build(BuildContext context) {
    final img = Image.asset(
      'assets/branding/main_logo.png',
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      semanticLabel: "MK's Garage",
    );
    if (!fade) return img;
    Widget edge(Widget child, Axis axis) => ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) => LinearGradient(
        begin: axis == Axis.horizontal
            ? Alignment.centerLeft
            : Alignment.topCenter,
        end: axis == Axis.horizontal
            ? Alignment.centerRight
            : Alignment.bottomCenter,
        colors: const [
          Color(0x00000000),
          Color(0xFF000000),
          Color(0xFF000000),
          Color(0x00000000),
        ],
        stops: const [0, .06, .94, 1],
      ).createShader(r),
      child: child,
    );
    return AspectRatio(
      aspectRatio: 1078 / 626,
      child: edge(edge(img, Axis.horizontal), Axis.vertical),
    );
  }
}

/// The app icon, small, for compact headers.
class BrandIcon extends StatelessWidget {
  final double size;
  const BrandIcon({super.key, this.size = 28});
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * .18),
    child: Image.asset(
      'assets/branding/app_icon_256.png',
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
      semanticLabel: "MK's Garage",
    ),
  );
}
