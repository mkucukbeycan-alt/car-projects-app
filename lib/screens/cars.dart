// Home: the garage seen from the front. The workshop wall with four stations
// (parts, tools, library, job board), then a parking bay per car with its
// side view and a museum-style plaque, then an empty bay to park a car.
// Pictures are layers in assets/garage; every label and number is live.
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../bay_picture.dart';
import '../brand.dart';
import '../format.dart';
import '../logos.dart';
import 'project.dart' show projectBar;
import '../models.dart';
import '../photos.dart';
import '../progress.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'car_editor.dart';
import 'library.dart';
import 'vehicle.dart';
import 'workshop.dart';

/// Garage colours from the design sheet.
class GC {
  static const carbon = Color(0xFF17191C);
  static const graphite = Color(0xFF303338);
  static const red = Color(0xFFC9362D);
  static const yellow = Color(0xFFBCA34D);
  static const silver = Color(0xFFD5D8DA);
  static const text = Color(0xFFF4F4F4);
  static const meta = Color(0xFFA5A8AC);
  static const green = Color(0xFF80C99B);
}

/// The look shared by every parking bay: floor texture, line paint and
/// overhead light. Changing it here restyles all bays at once; a second
/// theme can be added later without touching the bays or the cars.
class GarageTheme {
  final String floor;

  /// Floor texture pixels per screen pixel: 1 draws it pixel-sharp on
  /// every screen, so phones show the same grain as desktops.
  final double floorScale;
  final Color floorColor;
  final Color lines;
  final Color light;
  const GarageTheme({
    required this.floor,
    required this.floorScale,
    required this.floorColor,
    required this.lines,
    required this.light,
  });

  /// Dark concrete, yellow lines, warm amber workshop light like the wall
  /// stations (owner 2026-12-15).
  static const workshop = GarageTheme(
    floor: 'assets/garage/floor_dark.jpg',
    floorScale: 1,
    floorColor: Color(0xFF2C2B2A),
    lines: Color(0xFFC9A230),
    light: Color(0xFFFFC98A),
  );
}

const garageTheme = GarageTheme.workshop;

/// The widest the garage is drawn; it sits next to the menu rail.
const _maxWidth = 1100.0;

/// Outstanding work per car: open wishlist items and open notes marked as
/// a task. Questions and missing information are not counted.
Map<String, int> openTasks(Store st) => {
  for (final c in st.cars.where((c) => c.status != CarStatus.sold))
    c.id: openWork(st.wishOf(c.id), st.notesOf(c.id)),
};

class CarsPage extends StatelessWidget {
  const CarsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final parked = st.cars.where((c) => c.status != CarStatus.sold).toList();
    final sold = st.cars.where((c) => c.status == CarStatus.sold).toList();
    return Scaffold(
      backgroundColor: GC.carbon,
      body: !st.carsLoaded
          ? const Center(child: CircularProgressIndicator())
          : Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _maxWidth),
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    const WorkshopWall(),
                    if (st.error != null)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          '${st.error}',
                          style: const TextStyle(color: PL.red),
                        ),
                      ),
                    if (st.notice != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: Text(
                          '${st.notice}',
                          style: const TextStyle(color: PL.muted),
                        ),
                      ),
                    GarageFloor(
                      children: [
                        for (final (i, c) in parked.indexed)
                          ParkingBay(
                            no: i + 1,
                            scene: bayScene(c),
                            vehicle: VehicleDisplay(car: c),
                            plaque: SpecPlaque(car: c),
                            onTap: () =>
                                openPage(context, VehiclePage(carId: c.id)),
                          ),
                        ParkingBay(
                          no: parked.length + 1,
                          empty: true,
                          vehicle: const SizedBox.shrink(),
                          plaque: const _ParkPlaque(),
                          onTap: () => openPage(context, const CarEditor()),
                        ),
                      ],
                    ),
                    if (sold.isNotEmpty) ...[
                      const SectionTitle('Sold'),
                      for (final c in sold)
                        ListTile(
                          leading: CarThumb(c.thumb, size: 44),
                          title: Text(c.title),
                          subtitle: Text(
                            c.saleTarih.isEmpty ? 'Sold' : fmtD(c.saleTarih),
                          ),
                          onTap: () =>
                              openPage(context, VehiclePage(carId: c.id)),
                        ),
                    ],
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
    );
  }
}

/// The back wall: wordmark and the three stations (Parts, Tools, Library).
/// No counters (redesign stage 1): each car's plaque says its state.
class WorkshopWall extends StatelessWidget {
  const WorkshopWall({super.key});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: GC.carbon,
        image: DecorationImage(
          image: AssetImage('assets/garage/garage_wall.jpg'),
          fit: BoxFit.cover,
          alignment: Alignment.topCenter,
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 4, 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // The official logo, edges faded into the wall.
                  Flexible(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        height: MediaQuery.sizeOf(context).width >= 700
                            ? 132
                            : 96,
                        child: const BrandLogo(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  WorkshopStation(
                    asset: 'shelf_parts',
                    icon: Icons.inventory_2_outlined,
                    label: 'Parts',
                    counter: '',
                    onTap: () =>
                        openPage(context, const WorkshopPage(initialTab: 1)),
                  ),
                  WorkshopStation(
                    asset: 'cabinet_tools',
                    icon: Icons.handyman_outlined,
                    label: 'Tools',
                    counter: '',
                    onTap: () => openPage(context, const WorkshopPage()),
                  ),
                  WorkshopStation(
                    asset: 'shelf_library',
                    icon: Icons.menu_book_outlined,
                    label: 'Library',
                    counter: '',
                    onTap: () => openPage(context, const LibraryPage()),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One station on the wall: its picture and a plate with a live counter.
class WorkshopStation extends StatelessWidget {
  final String asset;
  final IconData icon;
  final String label;
  final String counter;
  final VoidCallback onTap;
  const WorkshopStation({
    super.key,
    required this.asset,
    required this.icon,
    required this.label,
    required this.counter,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Semantics(
        button: true,
        label: counter.isEmpty ? label : '$label, $counter',
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Column(
            children: [
              AspectRatio(
                // About 28% shorter on a desktop-wide garage.
                aspectRatio: MediaQuery.sizeOf(context).width >= 900
                    ? 1.8
                    : 1.03,
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(4),
                  ),
                  child: Image.asset(
                    'assets/garage/$asset.jpg',
                    fit: BoxFit.cover,
                    alignment: Alignment.topCenter,
                  ),
                ),
              ),
              Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                decoration: _plateDecoration(accent: false),
                child: Row(
                  children: [
                    if (MediaQuery.sizeOf(context).width >= 520) ...[
                      Icon(icon, size: 18, color: GC.silver),
                      const SizedBox(width: 5),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: GC.text,
                            ),
                          ),
                          if (counter.isNotEmpty)
                            Text(
                              counter,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: GC.meta,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Dark graphite with a faint brushed sheen and a thin metal edge.
BoxDecoration _plateDecoration({bool accent = true}) => BoxDecoration(
  gradient: const LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF3A3D43), GC.graphite, Color(0xFF24262A), GC.graphite],
    stops: [0, .35, .7, 1],
  ),
  borderRadius: BorderRadius.circular(6),
  border: Border.all(color: GC.silver.withValues(alpha: .28)),
  boxShadow: const [
    BoxShadow(color: Colors.black54, blurRadius: 10, offset: Offset(0, 3)),
  ],
);

/// One concrete floor under all the bays, so they join without seams:
/// the back wall fades into it at the top.
class GarageFloor extends StatelessWidget {
  final List<Widget> children;
  const GarageFloor({super.key, required this.children});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: garageTheme.floorColor,
      image: DecorationImage(
        image: AssetImage(garageTheme.floor),
        repeat: ImageRepeat.repeat,
        scale: garageTheme.floorScale * MediaQuery.devicePixelRatioOf(context),
      ),
    ),
    child: Stack(
      children: [
        // The wall's shadow falling onto the floor.
        const Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 36,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [GC.carbon, Color(0x0017191C)],
              ),
            ),
          ),
        ),
        Column(children: children),
      ],
    ),
  );
}

/// One parking bay on the floor: overhead light, painted yellow lines,
/// the bay number, the car standing on the line with its shadow, and the
/// plaque beside it. The bay keeps the proportions of the bay picture
/// (1024 × 318) up to a height cap, so a wide screen shows more bays.
class ParkingBay extends StatelessWidget {
  final int no;
  final Widget vehicle;
  final Widget plaque;
  final VoidCallback onTap;
  final bool empty;

  /// A finished picture of the whole bay (car, floor, lines and its own
  /// bay badge). It is shown whole in place of the drawn light, lines,
  /// shadow, car and number, at its own proportions.
  final String? scene;
  const ParkingBay({
    super.key,
    required this.no,
    required this.vehicle,
    required this.plaque,
    required this.onTap,
    this.empty = false,
    this.scene,
  });

  /// Where the front yellow line runs in the whole-bay pictures
  /// (2172 × 724): from 2.2% to 97.7% of the width, at 91% of the height.
  /// The picture is sized so that line matches the drawn bays' front line.
  static const sceneAspect = 2172 / 724;
  static const _sceneLineL = 48 / 2172, _sceneLineR = 2122 / 2172;
  static const _sceneLineY = 659 / 724;

  // Where things sit in the bay picture (1024 × 318 px).
  static const _w = 1024.0, _h = 318.0;
  static const _wheelLine = 228.0; // where the tyres touch the floor
  static const _carTop = 64.0;
  static const _maxH = 270.0; // tallest a bay is drawn

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final w = box.maxWidth;
      // On a phone the car gets most of the width and the plaque sits
      // below it; wider screens put the plaque beside the car.
      final narrow = w < 600;
      final h = narrow ? w / .64 * _h / _w : math.min(w * _h / _w, _maxH);
      final k = h / _h; // picture scale in this bay
      final f = _w * k; // width of the bay picture frame
      final base = _wheelLine * k;
      final plaqueLeft = f * .58;
      // A whole-bay picture is scaled so its yellow box is as big as the
      // drawn ones (front line on the same line), never cropped.
      final sceneW = math.min(
        w,
        (BayLines.frontR - BayLines.frontL) * k / (_sceneLineR - _sceneLineL),
      );
      final sceneH = sceneW / sceneAspect;
      final sceneLeft = math.max(
        0.0,
        BayLines.frontL * k - _sceneLineL * sceneW,
      );
      final sceneTop = math.max(
        0.0,
        BayLines.frontY * k - _sceneLineY * sceneH,
      );
      return InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            if (scene != null)
              Positioned(
                left: sceneLeft,
                top: sceneTop,
                width: sceneW,
                height: sceneH,
                child: Image.asset(scene!, fit: BoxFit.contain),
              )
            else ...[
              // Diffused overhead light: a soft brighter area behind the car.
              Positioned(
                left: 0,
                width: f,
                top: 0,
                height: h,
                child: CustomPaint(painter: BayLight(k: k)),
              ),
              // The painted yellow bay lines, drawn to the same measures as
              // the car so they stay aligned on every screen.
              Positioned(
                left: 0,
                top: 0,
                width: f,
                height: h,
                child: CustomPaint(
                  painter: BayLines(k: k, dashed: empty),
                ),
              ),
              if (empty)
                Positioned(
                  left: 0,
                  top: 0,
                  width: f,
                  height: h,
                  child: Image.asset(
                    'assets/garage/park_outline.png',
                    fit: BoxFit.fill,
                  ),
                ),
              if (!empty) ...[
                // Long soft shadow under the car body.
                Positioned(
                  left: f * .06,
                  width: f * .50,
                  top: base - 9 * k,
                  height: 17 * k,
                  child: const SoftShadow(Color(0x8C000000)),
                ),
                Positioned(
                  left: f * .05,
                  width: f * .52,
                  top: _carTop * k,
                  height: base - _carTop * k + 2,
                  child: vehicle,
                ),
              ],
              Positioned(
                left: 40 * k,
                top: 34 * k,
                child: _BayNumber(no: no, k: k),
              ),
            ],
            if (narrow)
              Padding(
                padding: EdgeInsets.fromLTRB(10, h * .84, 10, 6),
                child: plaque,
              )
            else
              Padding(
                padding: EdgeInsets.fromLTRB(plaqueLeft, 14 * k + 4, 10, 14),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    // The floor below the painted lines is trimmed.
                    minHeight: h * .86 - 28,
                    maxWidth: math.max(420, w * .42),
                  ),
                  child: Align(alignment: Alignment.topLeft, child: plaque),
                ),
              ),
          ],
        ),
      );
    },
  );
}

/// The overhead light of one bay in the bay picture's measures: a wide,
/// faint oval of warm light behind the car slot, fading into the floor.
class BayLight extends CustomPainter {
  final double k;
  const BayLight({required this.k});

  /// A soft oval of [colors] centred at ([x], [y]) in bay units.
  void _oval(
    Canvas canvas,
    double x,
    double y,
    double rx,
    double ry,
    List<Color> colors, {
    BlendMode mode = BlendMode.srcOver,
  }) {
    canvas.save();
    canvas.translate(x * k, y * k);
    canvas.scale(1, ry / rx);
    final r = rx * k;
    canvas.drawCircle(
      Offset.zero,
      r,
      Paint()
        ..blendMode = mode
        ..shader = RadialGradient(colors: colors)
            .createShader(Rect.fromCircle(center: Offset.zero, radius: r)),
    );
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final warm = garageTheme.light;
    // Light falling on the concrete behind and under the car brings out
    // its texture (overlay raises the floor's own contrast).
    _oval(canvas, 317, 200, 390, 120, [
      Colors.white.withValues(alpha: .32),
      Colors.white.withValues(alpha: 0),
    ], mode: BlendMode.overlay);
    // Warm glow from a lamp above the bay, like the wall stations.
    _oval(canvas, 317, 110, 400, 190, [
      warm.withValues(alpha: .16),
      warm.withValues(alpha: .07),
      warm.withValues(alpha: 0),
    ]);
  }

  @override
  bool shouldRepaint(BayLight old) => old.k != k;
}

/// The yellow lines of one bay in the bay picture's measures (1024 × 318,
/// scaled by [k]): a slightly widening frame round the car slot (5% to 57%
/// of the width), the back line behind the car at mid-wheel height, the
/// front line just below the tyres. The empty bay is dashed.
class BayLines extends CustomPainter {
  final double k;
  final bool dashed;
  const BayLines({required this.k, this.dashed = false});

  static const backY = 182.0, frontY = 244.0;
  static const backL = 38.0, backR = 596.0, frontL = 6.0, frontR = 628.0;

  @override
  void paint(Canvas canvas, Size size) {
    // Thin, slightly see-through paint: the concrete shows through a
    // little, like lines painted on a workshop floor.
    final paint = Paint()
      ..color = garageTheme.lines.withValues(alpha: dashed ? .55 : .8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5 * k
      ..strokeJoin = StrokeJoin.miter
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, .6 * k);
    Offset o(double x, double y) => Offset(x * k, y * k);
    final path = Path()
      ..moveTo(o(backL, backY).dx, o(backL, backY).dy)
      ..lineTo(o(frontL, frontY).dx, o(frontL, frontY).dy)
      ..lineTo(o(frontR, frontY).dx, o(frontR, frontY).dy)
      ..lineTo(o(backR, backY).dx, o(backR, backY).dy)
      ..close();
    if (!dashed) {
      canvas.drawPath(path, paint);
      return;
    }
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 22 * k) {
        canvas.drawPath(m.extractPath(d, d + 12 * k), paint);
      }
    }
  }

  @override
  bool shouldRepaint(BayLines old) => old.k != k || old.dashed != dashed;
}

/// The painted bay number on its dark tag.
class _BayNumber extends StatelessWidget {
  final int no;
  final double k;
  const _BayNumber({required this.no, required this.k});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(8, 3, 12, 3),
    decoration: const ShapeDecoration(
      color: Color(0xE61C1A16),
      shape: BeveledRectangleBorder(
        borderRadius: BorderRadius.only(bottomRight: Radius.circular(10)),
      ),
    ),
    child: Text(
      'P${no.toString().padLeft(2, '0')}',
      style: PL.display((26 * k).clamp(16, 24), color: GC.yellow),
    ),
  );
}

/// The car in its bay: its own side view, a built-in one, a framed photo,
/// or the outline of its body style with the brand logo.
class VehicleDisplay extends StatelessWidget {
  final Car car;
  const VehicleDisplay({super.key, required this.car});
  @override
  Widget build(BuildContext context) => BayPicture(car, shadows: true);
}

/// The museum plate beside the car.
class SpecPlaque extends StatelessWidget {
  final Car car;
  const SpecPlaque({super.key, required this.car});

  /// Engine, gearbox and drive as they are now; changes show the factory.
  static String mechanics(Car c) {
    final out = <String>[];
    for (final k in const ['Engine', 'Gearbox', 'Drive']) {
      for (final l in c.spec.where((l) => l.key == k)) {
        if (l.changed) {
          out.add(l.factory.isEmpty ? l.now : '${l.now} (from ${l.factory})');
        } else if (l.factory.isNotEmpty) {
          out.add(l.factory);
        }
      }
    }
    return out.join(' · ');
  }

  static String colourOf(Car c) {
    for (final l in c.spec.where((l) => l.key == 'Colour')) {
      final now = l.now.isNotEmpty ? l.now : l.factory;
      if (now.isNotEmpty) return now;
    }
    return c.color;
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final brand = Logos.forCar(car.logo, car.make);
    final name = car.name.isNotEmpty
        ? car.name
        : [car.make, car.model].where((x) => x.isNotEmpty).join(' ');
    final variant = [
      if (car.generation.isNotEmpty)
        car.generation
      else if (car.name.isNotEmpty && car.model.isNotEmpty)
        car.model,
      if (car.year != null) '${car.year}',
    ].join(' · ');
    const meta = TextStyle(color: GC.meta, fontSize: 12, height: 1.3);
    // Current colour and drive (and engine), each marked when not factory.
    final lines = <(String, SpecLine?)>[];
    for (final k in const ['Colour', 'Drive', 'Engine']) {
      final l = car.spec.where((l) => l.key == k).firstOrNull;
      final now = l == null
          ? (k == 'Colour' ? car.color : '')
          : (l.now.isNotEmpty ? l.now : l.factory);
      if (now.isNotEmpty) lines.add((now, l != null && l.changed ? l : null));
    }
    return Container(
      decoration: _plateDecoration(),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Container(
          decoration: const BoxDecoration(
            border: Border(left: BorderSide(color: GC.red, width: 4)),
          ),
          padding: const EdgeInsets.fromLTRB(10, 9, 8, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (brand != null) ...[
                    LogoBadge(brand, size: 26),
                    const SizedBox(width: 7),
                  ],
                  Expanded(
                    child: Text(
                      name.isEmpty ? 'Unnamed car' : name,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: GC.text,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        height: 1.15,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              if (variant.isNotEmpty) Text(variant, style: meta),
              for (final (v, changed) in lines)
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        v,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: meta,
                      ),
                    ),
                    if (changed != null) _ModifiedMark(line: changed),
                  ],
                ),
              if (car.condition.isNotEmpty || car.status != CarStatus.garage)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      if (car.condition.isNotEmpty)
                        Pill(
                          car.condition,
                          car.condition == 'Running' ? GC.green : GC.yellow,
                        ),
                      if (car.status != CarStatus.garage)
                        Pill(car.status.label, statusColor(car.status)),
                    ],
                  ),
                ),
              if (car.km != null) Text('${nf(car.km)} km', style: meta),
              const SizedBox(height: 7),
              ?projectBar(st.wishOf(car.id), size: 11.5),
              Text(
                outstandingText(st.wishOf(car.id)),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: GC.text, fontSize: 11.5),
              ),
              const Divider(height: 12, color: Color(0xFF45484E)),
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 2,
                      children: [
                        _count(
                          Icons.inventory_2_outlined,
                          '${st.buildOf(car.id).where((b) => b.isPart).length} parts',
                        ),
                        _count(
                          Icons.photo_outlined,
                          '${st.photosOf(car.id).length} photos',
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, size: 18, color: GC.silver),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _count(IconData icon, String text) => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    Icon(icon, size: 14, color: GC.meta),
    const SizedBox(width: 3),
    Text(text, style: const TextStyle(color: GC.text, fontSize: 11.5)),
  ],
);

/// A small "Modified" mark; tapping it shows what the factory fitted.
class _ModifiedMark extends StatelessWidget {
  final SpecLine line;
  const _ModifiedMark({required this.line});
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(line.key),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Factory', style: TextStyle(color: GC.meta)),
            Text(line.factory.isEmpty ? 'Not recorded' : line.factory),
            const SizedBox(height: 10),
            const Text('Current', style: TextStyle(color: GC.meta)),
            Text(line.now, style: const TextStyle(fontWeight: FontWeight.w700)),
            if (line.tarih.isNotEmpty || line.note.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                [
                  if (line.tarih.isNotEmpty) 'Changed ${fmtD(line.tarih)}',
                  line.note,
                ].where((x) => x.isNotEmpty).join(' · '),
                style: const TextStyle(color: GC.meta, fontSize: 12),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Close'),
          ),
        ],
      ),
    ),
    child: const Padding(
      padding: EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      child: Text(
        'Modified',
        style: TextStyle(
          color: PL.orange,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

/// The plate on the empty bay.
class _ParkPlaque extends StatelessWidget {
  const _ParkPlaque();
  @override
  Widget build(BuildContext context) => Container(
    decoration: _plateDecoration(),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        decoration: const BoxDecoration(
          border: Border(left: BorderSide(color: GC.red, width: 4)),
        ),
        padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
        child: const Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Park a car',
                    style: TextStyle(
                      color: GC.text,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Add a new vehicle to your garage',
                    style: TextStyle(color: GC.meta, fontSize: 12),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: GC.silver),
          ],
        ),
      ),
    ),
  );
}
