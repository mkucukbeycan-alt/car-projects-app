// Home, drawn as a garage: cars in parking bays with their summary tag,
// shelves for parts, tools and supplies, and sold cars at the end.
import 'package:material_ui/material_ui.dart';

import '../progress.dart';
import '../format.dart';
import '../models.dart';
import '../photos.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'car_editor.dart';
import 'car_page.dart';
import 'garage_art.dart';
import 'import_page.dart';
import 'rates.dart';
import 'workshop.dart';

class CarsPage extends StatelessWidget {
  const CarsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: "MK'S ", style: PL.display(26)),
              TextSpan(
                text: 'GARAGE',
                style: PL.display(26, color: PL.red),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Import Excel',
            icon: const Icon(Icons.upload_file),
            onPressed: () => openPage(context, const ImportPage()),
          ),
          IconButton(
            tooltip: 'Exchange rates',
            icon: const Icon(Icons.currency_exchange),
            onPressed: () => openPage(context, const RatesPage()),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openPage(context, const CarEditor()),
        icon: const Icon(Icons.add),
        label: const Text('Add car'),
      ),
      body: !st.carsLoaded
          ? const Center(child: CircularProgressIndicator())
          : st.cars.isEmpty
          ? _empty(context)
          : _GarageScene(),
    );
  }

  Widget _empty(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CarArt(width: 260, color: PL.muted),
          const SizedBox(height: 20),
          Text('THE GARAGE IS EMPTY', style: PL.heading(22)),
          const SizedBox(height: 8),
          const Text(
            'Import a cost workbook to bring in a car with its costs, '
            'or add a car by hand.',
            textAlign: TextAlign.center,
            style: TextStyle(color: PL.muted),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => openPage(context, const ImportPage()),
            icon: const Icon(Icons.upload_file),
            label: const Text('Import Excel'),
          ),
        ],
      ),
    ),
  );
}

/// The garage, drawn: shelves on the back wall, cars from above in painted
/// bays with their name tags, the workbench, the door, and sold cars after.
class _GarageScene extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final parked = st.cars.where((c) => c.status != CarStatus.sold).toList();
    final sold = st.cars.where((c) => c.status == CarStatus.sold).toList();
    final todo = {
      for (final c in parked)
        c.id:
            st.notesOf(c.id).where((n) => n.open).length +
            st.wishOf(c.id).where((w) => w.status == 'Open').length,
    };
    return LayoutBuilder(
      builder: (context, box) {
        final cols = (box.maxWidth / 200).floor().clamp(2, 6);
        final bayW = box.maxWidth / cols;
        const bayH = 300.0;
        final tiles = <Widget>[
          for (final (i, c) in parked.indexed) _Bay(car: c, no: i + 1),
          _EmptyBay(no: parked.length + 1),
          _Bench(open: todo.values.fold(0, (a, b) => a + b), todo: todo),
        ];
        return ListView(
          padding: EdgeInsets.zero,
          children: [
            if (st.error != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  '${st.error}',
                  style: const TextStyle(color: PL.red),
                ),
              ),
            CustomPaint(
              painter: const FloorPainter(),
              child: Column(
                children: [
                  _BackWall(width: box.maxWidth),
                  Wrap(
                    children: [
                      for (final t in tiles)
                        SizedBox(width: bayW, height: bayH, child: t),
                    ],
                  ),
                  const _Door(),
                ],
              ),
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
            const SizedBox(height: 96),
          ],
        );
      },
    );
  }
}

/// The back wall: parts rack, tool pegboard, library shelf.
class _BackWall extends StatelessWidget {
  final double width;
  const _BackWall({required this.width});
  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    Widget unit(ShelfKind k, String label, VoidCallback? onTap) => Expanded(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 10, 6, 6),
          child: Column(
            children: [
              SizedBox(
                height: 64,
                width: double.infinity,
                child: CustomPaint(painter: ShelfPainter(k)),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: .5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2B2E33), Color(0xFF34373D)],
        ),
        border: Border(bottom: BorderSide(color: Color(0xFF1F2125), width: 6)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        children: [
          unit(
            ShelfKind.parts,
            'PARTS · ${st.parts.length}',
            () => openPage(context, const WorkshopPage(initialTab: 1)),
          ),
          unit(
            ShelfKind.tools,
            'TOOLS & SUPPLIES · ${st.shelf.length}',
            () => openPage(context, const WorkshopPage()),
          ),
          unit(
            ShelfKind.library,
            'LIBRARY · SOON',
            () => snack(
              context,
              'The library of manuals and catalogues is the next step.',
            ),
          ),
        ],
      ),
    );
  }
}

/// Yellow lines either side and the bay number painted at the front.
class _BayLines extends StatelessWidget {
  final int no;
  final Widget child;
  const _BayLines({required this.no, required this.child});
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(vertical: 10),
    decoration: const BoxDecoration(
      border: Border(
        left: BorderSide(color: PL.yellow, width: 3),
        right: BorderSide(color: PL.yellow, width: 3),
      ),
    ),
    child: Stack(
      children: [
        Positioned.fill(child: child),
        Positioned(
          left: 0,
          right: 0,
          bottom: 2,
          child: Text(
            'P$no',
            textAlign: TextAlign.center,
            style: PL.display(20, color: PL.yellow.withValues(alpha: .5)),
          ),
        ),
      ],
    ),
  );
}

/// One bay: the car from above and its name tag.
class _Bay extends StatelessWidget {
  final Car car;
  final int no;
  const _Bay({required this.car, required this.no});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final prog = carProgress(
      st.wishOf(car.id),
      st.budgetOf(car.id),
      st.costsOf(car.id),
      st.money,
    );
    final classic = (car.year ?? 2000) < 1990;
    return _BayLines(
      no: no,
      child: InkWell(
        onTap: () => openPage(context, CarPage(carId: car.id)),
        child: Column(
          children: [
            // Wheel stop.
            Container(
              margin: const EdgeInsets.only(top: 6),
              width: 56,
              height: 6,
              decoration: BoxDecoration(
                color: const Color(0xFF9CA3AF),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: classic ? 66 : 62,
              height: classic ? 150 : 136,
              child: CustomPaint(
                painter: TopCarPainter(paintOf(car.color), classic: classic),
              ),
            ),
            const Spacer(),
            // Name tag.
            Container(
              margin: const EdgeInsets.fromLTRB(8, 0, 8, 26),
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
              decoration: BoxDecoration(
                color: const Color(0xE60B0C0E),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF2F3237)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    car.title.isEmpty ? 'Unnamed car' : car.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    [
                      if (car.year != null) '${car.year}',
                      if (car.color.isNotEmpty) car.color,
                      if (car.km != null) '${nf(car.km)} km',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: PL.muted, fontSize: 11),
                  ),
                  if (prog.total > 0) ...[
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: prog.frac,
                        minHeight: 5,
                        color: PL.green,
                        backgroundColor: PL.border,
                      ),
                    ),
                  ],
                  const SizedBox(height: 3),
                  Text(
                    [
                      if (prog.total > 0) '${(prog.frac * 100).round()}%',
                      '${st.buildOf(car.id).length} parts',
                      '${st.photosOf(car.id).length} photos',
                    ].join(' · '),
                    maxLines: 1,
                    style: const TextStyle(color: PL.muted, fontSize: 10),
                  ),
                  if (car.status != CarStatus.garage)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Pill(car.status.label, statusColor(car.status)),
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

class _EmptyBay extends StatelessWidget {
  final int no;
  const _EmptyBay({required this.no});
  @override
  Widget build(BuildContext context) => _BayLines(
    no: no,
    child: InkWell(
      onTap: () => openPage(context, const CarEditor()),
      child: Center(
        child: Container(
          width: 110,
          height: 140,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: PL.muted.withValues(alpha: .5), width: 2),
          ),
          child: const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.add, size: 34, color: PL.muted),
              Text('Park a car', style: TextStyle(color: PL.muted)),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The workbench: open to-dos across the cars.
class _Bench extends StatelessWidget {
  final int open;
  final Map<String, int> todo;
  const _Bench({required this.open, required this.todo});
  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    return InkWell(
      onTap: () => showModalBottomSheet(
        context: context,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('ON THE WORKBENCH', style: PL.heading(20)),
              for (final e in todo.entries)
                if (st.car(e.key) case final car?)
                  ListTile(
                    leading: const Icon(Icons.checklist),
                    title: Text(car.title),
                    trailing: Text('${e.value} open'),
                    onTap: () {
                      Navigator.pop(c);
                      openPage(context, CarPage(carId: car.id, initialTab: 3));
                    },
                  ),
            ],
          ),
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 140,
              height: 60,
              child: CustomPaint(painter: BenchPainter()),
            ),
            const SizedBox(height: 8),
            const Text(
              'WORKBENCH',
              style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: .5),
            ),
            Text(
              '$open to do',
              style: const TextStyle(color: PL.yellow, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

/// The roller door along the front.
class _Door extends StatelessWidget {
  const _Door();
  @override
  Widget build(BuildContext context) => Container(
    height: 44,
    decoration: const BoxDecoration(
      color: Color(0xFF25272B),
      border: Border(top: BorderSide(color: Color(0xFF3A3D42), width: 3)),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        for (var i = 0; i < 3; i++)
          Container(height: 2, color: const Color(0xFF33363B)),
      ],
    ),
  );
}
