// Home, drawn as a garage: cars in parking bays with their summary tag,
// shelves for parts, tools and supplies, and sold cars at the end.
import 'package:material_ui/material_ui.dart';

import '../progress.dart';
import '../format.dart';
import '../logos.dart';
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

/// The garage seen from above: wall cabinets at the back, then one bay per
/// car with the car's own photo inside a car outline and its logo, and
/// sold cars after.
class _GarageScene extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final parked = st.cars.where((c) => c.status != CarStatus.sold).toList();
    final sold = st.cars.where((c) => c.status == CarStatus.sold).toList();
    return LayoutBuilder(
      builder: (context, box) {
        final cols = (box.maxWidth / 460).floor().clamp(1, 3);
        final bayW = box.maxWidth / cols;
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
            const _Cabinets(),
            CustomPaint(
              painter: const FloorPainter(),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Wrap(
                  children: [
                    for (final (i, c) in parked.indexed)
                      SizedBox(
                        width: bayW,
                        child: _Bay(car: c, no: i + 1),
                      ),
                    SizedBox(
                      width: bayW,
                      child: _EmptyBay(no: parked.length + 1),
                    ),
                  ],
                ),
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

/// The back wall: four cabinets with what is in them.
class _Cabinets extends StatelessWidget {
  const _Cabinets();
  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final parked = st.cars.where((c) => c.status != CarStatus.sold);
    final todo = {
      for (final c in parked)
        c.id:
            st.notesOf(c.id).where((n) => n.open).length +
            st.wishOf(c.id).where((w) => w.status == 'Open').length,
    };
    final open = todo.values.fold(0, (a, b) => a + b);
    Widget cab(IconData icon, String title, String sub, VoidCallback onTap) =>
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Material(
              color: const Color(0xFF202329),
              borderRadius: BorderRadius.circular(6),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: Container(
                  height: 78,
                  padding: const EdgeInsets.fromLTRB(10, 10, 8, 8),
                  decoration: const BoxDecoration(
                    border: Border(
                      top: BorderSide(color: Color(0xFF3A3E46), width: 2),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, size: 20, color: PL.muted),
                      const Spacer(),
                      Text(
                        title.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: PL.heading(15),
                      ),
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: PL.muted, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
    return Container(
      color: const Color(0xFF16181C),
      padding: const EdgeInsets.fromLTRB(9, 9, 9, 9),
      child: Row(
        children: [
          cab(
            Icons.inventory_2_outlined,
            'Parts',
            '${st.parts.length} spare',
            () => openPage(context, const WorkshopPage(initialTab: 1)),
          ),
          cab(
            Icons.handyman_outlined,
            'Tools',
            '${st.shelf.length} items',
            () => openPage(context, const WorkshopPage()),
          ),
          cab(
            Icons.menu_book_outlined,
            'Library',
            'coming',
            () => snack(
              context,
              'The library of manuals and catalogues is the next step.',
            ),
          ),
          cab(
            Icons.checklist,
            'To do',
            '$open open',
            () => showModalBottomSheet(
              context: context,
              showDragHandle: true,
              builder: (c) => SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final e in todo.entries)
                      if (st.car(e.key) case final car?)
                        ListTile(
                          leading: const Icon(Icons.checklist),
                          title: Text(car.title),
                          trailing: Text('${e.value} open'),
                          onTap: () {
                            Navigator.pop(c);
                            openPage(
                              context,
                              CarPage(carId: car.id, initialTab: 3),
                            );
                          },
                        ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A bay: thin painted lines, the number, the car shape with the car's
/// photo and logo, and its summary beside it.
class _BayFrame extends StatelessWidget {
  final int no;
  final Widget car;
  final Widget? info;
  final VoidCallback onTap;
  const _BayFrame({
    required this.no,
    required this.car,
    required this.onTap,
    this.info,
  });
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      height: 150,
      margin: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: PL.yellow.withValues(alpha: .7), width: 2),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 26,
            child: RotatedBox(
              quarterTurns: 3,
              child: Text(
                'P$no',
                textAlign: TextAlign.center,
                style: PL
                    .heading(14)
                    .copyWith(
                      color: PL.yellow.withValues(alpha: .55),
                      letterSpacing: 2,
                    ),
              ),
            ),
          ),
          Expanded(flex: 11, child: Center(child: car)),
          if (info != null) ...[
            const SizedBox(width: 12),
            Expanded(flex: 9, child: info!),
          ],
        ],
      ),
    ),
  );
}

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
    final brand = Logos.forCar(
      car.logo,
      car.make.isEmpty ? car.name : car.make,
    );
    return _BayFrame(
      no: no,
      onTap: () => openPage(context, CarPage(carId: car.id)),
      car: CarShape(
        photo: car.thumb.isNotEmpty ? car.thumb : car.photo,
        logo: brand,
      ),
      info: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            car.title.isEmpty ? 'Unnamed car' : car.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: PL.heading(17),
          ),
          const SizedBox(height: 2),
          Text(
            [
              if (car.year != null) '${car.year}',
              if (car.color.isNotEmpty) car.color,
              if (car.km != null) '${nf(car.km)} km',
            ].join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: PL.muted, fontSize: 11),
          ),
          if (prog.total > 0) ...[
            const SizedBox(height: 7),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: prog.frac,
                minHeight: 3,
                color: PL.green,
                backgroundColor: PL.border,
              ),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            [
              if (prog.total > 0) '${(prog.frac * 100).round()}%',
              '${st.buildOf(car.id).length} parts',
              '${st.photosOf(car.id).length} photos',
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: PL.muted, fontSize: 10),
          ),
          if (car.status != CarStatus.garage)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Pill(car.status.label, statusColor(car.status)),
            ),
        ],
      ),
    );
  }
}

class _EmptyBay extends StatelessWidget {
  final int no;
  const _EmptyBay({required this.no});
  @override
  Widget build(BuildContext context) => _BayFrame(
    no: no,
    onTap: () => openPage(context, const CarEditor()),
    car: const CarShape(empty: true),
    info: const Text('Park a car', style: TextStyle(color: PL.muted)),
  );
}
