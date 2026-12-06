// MK's Garage design system (Mehmet, 6 Dec 2026): carbon black, graphite
// surfaces, racing red accent, bay yellow, progress green, Roboto for
// content and a bold italic condensed face for the wordmark and numbers.
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

class PL {
  static const bg = Color(0xFF17191C); // carbon black
  static const surface = Color(0xFF303338); // graphite
  static const surface2 = Color(0xFF232529);
  static const border = Color(0xFF45484E);
  static const text = Color(0xFFF4F4F4);
  static const muted = Color(0xFFA5A8AC);
  static const metal = Color(0xFFD5D8DA); // metallic accent
  static const red = Color(0xFFC9362D); // racing red
  static const redDark = Color(0xFF9E2A23);
  static const yellow = Color(0xFFBCA34D); // bay yellow
  static const blue = Color(0xFF4DA3FF);
  static const green = Color(0xFF80C99B); // progress green
  static const purple = Color(0xFFC77DFF);
  static const orange = Color(0xFFFF8A3D);

  /// One colour per category, in category order; repeats after six.
  static const catColors = [blue, purple, yellow, red, green, orange];
  static Color forCat(int pos) =>
      catColors[(pos < 0 ? 0 : pos) % catColors.length];

  /// Bars for other breakdowns cycle through the same palette.
  static Color series(int i) =>
      [red, yellow, blue, green, purple, orange][i % 6];

  /// Bold italic condensed display type for numbers and headings.
  static TextStyle display(
    double size, {
    Color color = text,
    FontWeight weight = FontWeight.w800,
  }) => GoogleFonts.barlowCondensed(
    fontSize: size,
    fontStyle: FontStyle.italic,
    fontWeight: weight,
    color: color,
    height: 1,
  );

  static TextStyle heading([double size = 20]) => GoogleFonts.barlowCondensed(
    fontSize: size,
    fontStyle: FontStyle.italic,
    fontWeight: FontWeight.w600,
    color: text,
    letterSpacing: .5,
  );

  static ThemeData theme() {
    final base = ThemeData(
      brightness: Brightness.dark,
      colorScheme: const ColorScheme.dark(
        primary: red,
        onPrimary: Colors.white,
        primaryContainer: redDark,
        onPrimaryContainer: Colors.white,
        secondary: yellow,
        onSecondary: bg,
        tertiary: blue,
        surface: bg,
        onSurface: text,
        surfaceContainerHighest: border,
        surfaceContainerHigh: surface,
        surfaceContainer: surface,
        surfaceContainerLow: surface2,
        onSurfaceVariant: muted,
        outline: muted,
        outlineVariant: border,
        error: Color(0xFFFF6B6B),
      ),
      scaffoldBackgroundColor: bg,
    );
    return base.copyWith(
      textTheme: GoogleFonts.robotoTextTheme(base.textTheme)
          .apply(bodyColor: text, displayColor: text),
      cardTheme: const CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(8)),
          side: BorderSide(color: border),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        foregroundColor: text,
        elevation: 0,
        titleTextStyle: heading(22),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: red,
        side: const BorderSide(color: border),
        labelStyle: const TextStyle(color: text),
        secondaryLabelStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        checkmarkColor: Colors.white,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: red),
        ),
        hintStyle: const TextStyle(color: muted),
      ),
      dividerTheme: const DividerThemeData(color: border, space: 1),
      bottomSheetTheme: const BottomSheetThemeData(backgroundColor: surface2),
      dialogTheme: const DialogThemeData(backgroundColor: surface),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: green,
        linearTrackColor: border,
      ),
    );
  }
}

/// Two-row checkered flag strip.
class CheckeredStrip extends StatelessWidget {
  final double cell;
  const CheckeredStrip({super.key, this.cell = 10});
  @override
  Widget build(BuildContext context) => SizedBox(
    height: cell * 2,
    width: double.infinity,
    child: CustomPaint(painter: _CheckerPainter(cell)),
  );
}

class _CheckerPainter extends CustomPainter {
  final double cell;
  _CheckerPainter(this.cell);
  @override
  void paint(Canvas canvas, Size size) {
    final light = Paint()..color = PL.text.withValues(alpha: .9);
    for (var row = 0; row < 2; row++) {
      for (var i = 0; i * cell < size.width; i++) {
        if ((i + row).isEven) {
          canvas.drawRect(
            Rect.fromLTWH(i * cell, row * cell, cell, cell),
            light,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_CheckerPainter old) => old.cell != cell;
}

/// Line-art GT car with speed lines, used as decoration.
/// Highlight-line side view of a 911 GT3 RS (from Mehmet's picture):
/// light strokes on a transparent background, tinted with [color].
class CarArt extends StatelessWidget {
  final double width;
  final Color color;
  const CarArt({super.key, this.width = 230, this.color = Colors.white});
  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/car_lines.png',
    width: width,
    height: width * 150 / 666,
    color: color,
    colorBlendMode: BlendMode.srcIn,
    filterQuality: FilterQuality.medium,
  );
}

/// The red hero band with a diagonal cut, as in the mockup.
class HeroBand extends StatelessWidget {
  final Widget child;
  final double height;
  const HeroBand({super.key, required this.child, this.height = 150});
  @override
  Widget build(BuildContext context) => Container(
    height: height,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      gradient: const LinearGradient(
        begin: Alignment(-1, -.6),
        end: Alignment(1, .6),
        colors: [
          PL.red,
          PL.red,
          PL.redDark,
          PL.redDark,
          PL.surface,
          PL.surface,
        ],
        stops: [0, .58, .58, .62, .62, 1],
      ),
    ),
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}
