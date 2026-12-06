// Home: the garage seen from the front. The workshop wall with four stations
// (parts, tools, library, job board), then a parking bay per car with its
// side view and a museum-style plaque, then an empty bay to park a car.
// Pictures are layers in assets/garage; every label and number is live.
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../bay_picture.dart';
import '../format.dart';
import '../logos.dart';
import '../models.dart';
import '../photos.dart';
import '../progress.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'car_editor.dart';
import 'car_page.dart';
import 'dossier.dart';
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
                    GarageFloor(
                      children: [
                        for (final (i, c) in parked.indexed)
                          ParkingBay(
                            no: i + 1,
                            vehicle: VehicleDisplay(car: c),
                            plaque: SpecPlaque(car: c),
                            onTap: () =>
                                openPage(context, DossierPage(carId: c.id)),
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
                          onTap: () => openPage(context, CarPage(carId: c.id)),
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

/// The back wall: wordmark, counts, settings, and the four stations.
class WorkshopWall extends StatelessWidget {
  const WorkshopWall({super.key});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final parked = st.cars.where((c) => c.status != CarStatus.sold).length;
    final tasks = openTasks(st).values.fold(0, (a, b) => a + b);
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
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: "MK'S ", style: PL.display(32)),
                              TextSpan(
                                text: 'GARAGE',
                                style: PL.display(32, color: GC.red),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'PRIVATE WORKSHOP',
                          style: TextStyle(
                            color: GC.meta,
                            fontSize: 11,
                            letterSpacing: 3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const SizedBox(height: 22),
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: Text(
                          '$parked ${parked == 1 ? 'vehicle' : 'vehicles'}'
                          ' · $tasks open ${tasks == 1 ? 'task' : 'tasks'}',
                          style: const TextStyle(
                            color: GC.text,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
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
                    counter: '${st.parts.length} spare',
                    onTap: () =>
                        openPage(context, const WorkshopPage(initialTab: 1)),
                  ),
                  WorkshopStation(
                    asset: 'cabinet_tools',
                    icon: Icons.handyman_outlined,
                    label: 'Tools',
                    counter: '${st.shelf.length} items',
                    onTap: () => openPage(context, const WorkshopPage()),
                  ),
                  WorkshopStation(
                    asset: 'shelf_library',
                    icon: Icons.menu_book_outlined,
                    label: 'Library',
                    counter: 'Manuals',
                    onTap: () => snack(
                      context,
                      'The library of manuals and parts catalogues is next.',
                    ),
                  ),
                  WorkshopStation(
                    asset: 'job_board',
                    icon: Icons.assignment_outlined,
                    label: 'Job board',
                    counter: '$tasks open',
                    onTap: () => _jobBoard(context),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _jobBoard(BuildContext context) {
    final st = StoreScope.of(context);
    final todo = openTasks(st);
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('JOB BOARD', style: PL.heading(20)),
            for (final e in todo.entries)
              if (st.car(e.key) case final car?)
                ListTile(
                  leading: const Icon(Icons.assignment_outlined),
                  title: Text(car.title),
                  subtitle: const Text('Open wishlist items and tasks'),
                  trailing: Text('${e.value} open'),
                  onTap: () {
                    Navigator.pop(c);
                    openPage(context, CarPage(carId: car.id, initialTab: 3));
                  },
                ),
            const SizedBox(height: 12),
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
        label: '$label, $counter',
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
    decoration: const BoxDecoration(
      color: Color(0xFF3A3937),
      image: DecorationImage(
        image: AssetImage('assets/garage/floor.jpg'),
        repeat: ImageRepeat.repeat,
        scale: 1.4,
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
  const ParkingBay({
    super.key,
    required this.no,
    required this.vehicle,
    required this.plaque,
    required this.onTap,
    this.empty = false,
  });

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
      return InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            // Overhead light on the bay.
            Positioned(
              left: 0,
              width: f * .62,
              top: 0,
              height: h,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0, .1),
                    radius: .5,
                    colors: [Color(0x14FFF4DC), Color(0x00FFF4DC)],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              top: 0,
              width: f,
              height: h,
              child: Image.asset(
                'assets/garage/bay_lines.png',
                fit: BoxFit.fill,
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
              // Shadow under the car.
              Positioned(
                left: f * .07,
                width: f * .48,
                top: base - 10 * k,
                height: 20 * k,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      colors: [Color(0xCC000000), Color(0x00000000)],
                    ),
                  ),
                ),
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
            if (narrow)
              Padding(
                padding: EdgeInsets.fromLTRB(10, h * .84, 10, 18),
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
  Widget build(BuildContext context) => BayPicture(car);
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
    final prog = restorationProgress(
      car,
      st.wishOf(car.id),
      st.budgetOf(car.id),
      st.costsOf(car.id),
      st.money,
    );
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
              Text(
                progressText(prog),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: prog.total == 0 ? GC.meta : GC.text,
                  fontSize: 11.5,
                ),
              ),
              if (prog.total > 0) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: prog.frac,
                          minHeight: 5,
                          color: GC.green,
                          backgroundColor: const Color(0xFF4A4D52),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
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
                          '${st.buildOf(car.id).length} parts',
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
