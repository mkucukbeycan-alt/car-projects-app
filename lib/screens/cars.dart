// Home, drawn as a garage: cars in parking bays with their summary tag,
// shelves for parts, tools and supplies, and sold cars at the end.
import 'package:material_ui/material_ui.dart';

import '../net_photo.dart';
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
          : LayoutBuilder(
              builder: (context, box) {
                final cols = (box.maxWidth / 340).floor().clamp(1, 4);
                final parked = st.cars.where((c) => c.status != CarStatus.sold);
                final sold = st.cars.where((c) => c.status == CarStatus.sold);
                Widget grid(List<Widget> tiles) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Wrap(
                    children: [
                      for (final t in tiles)
                        SizedBox(width: (box.maxWidth - 24) / cols, child: t),
                    ],
                  ),
                );
                var n = 0;
                return ListView(
                  padding: const EdgeInsets.only(bottom: 96),
                  children: [
                    if (st.error != null)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          '${st.error}',
                          style: const TextStyle(color: PL.red),
                        ),
                      ),
                    const SectionTitle('Parking'),
                    grid([
                      for (final c in parked) _Bay(car: c, no: ++n),
                      _EmptyBay(no: ++n),
                    ]),
                    const SectionTitle('Shelves'),
                    _Shelves(cols: cols * 2),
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
                  ],
                );
              },
            ),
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

/// One parking bay: painted lines, the car's photo and its summary tag.
class _Bay extends StatelessWidget {
  final Car car;
  final int no;
  const _Bay({required this.car, required this.no});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final brand = Logos.forCar(
      car.logo,
      car.make.isEmpty ? car.name : car.make,
    );
    final prog = carProgress(
      st.wishOf(car.id),
      st.budgetOf(car.id),
      st.costsOf(car.id),
      st.money,
    );
    final parts = st.buildOf(car.id).length;
    final photos = st.photosOf(car.id).length;
    return _BayFrame(
      no: no,
      onTap: () => openPage(context, CarPage(carId: car.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: AspectRatio(
              aspectRatio: 16 / 10,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (car.photo.isNotEmpty)
                    NetPhoto(imageUrl: car.photo, fit: BoxFit.cover)
                  else
                    Container(
                      color: PL.surface2,
                      padding: const EdgeInsets.all(24),
                      child: brand != null
                          ? Image.asset(brand.asset, fit: BoxFit.contain)
                          : const CarArt(color: PL.muted),
                    ),
                  Positioned(
                    right: 8,
                    top: 8,
                    child: Pill(car.status.label, statusColor(car.status)),
                  ),
                  if (brand != null && car.photo.isNotEmpty)
                    Positioned(
                      left: 8,
                      bottom: 8,
                      child: LogoBadge(brand, size: 34),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          // The summary tag.
          Text(
            car.title.isEmpty ? 'Unnamed car' : car.title,
            style: PL.heading(20),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            [
              if (car.year != null) '${car.year}',
              car.make,
              car.model,
              car.color,
            ].where((x) => x.isNotEmpty).join(' · '),
            style: const TextStyle(color: PL.muted, fontSize: 13),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          if (prog.total > 0) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: prog.frac,
                minHeight: 6,
                color: PL.green,
                backgroundColor: PL.border,
              ),
            ),
            const SizedBox(height: 4),
          ],
          Text(
            [
              if (prog.total > 0) '${(prog.frac * 100).round()}% done',
              '$parts parts',
              '$photos photos',
              if (car.km != null) '${nf(car.km)} km',
            ].join(' · '),
            style: const TextStyle(fontSize: 12, color: PL.muted),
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
    child: const SizedBox(
      height: 120,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_circle_outline, size: 36, color: PL.muted),
            SizedBox(height: 6),
            Text('Park a car', style: TextStyle(color: PL.muted)),
          ],
        ),
      ),
    ),
  );
}

/// Asphalt with yellow bay lines and the bay number painted at the front.
class _BayFrame extends StatelessWidget {
  final int no;
  final Widget child;
  final VoidCallback onTap;
  const _BayFrame({required this.no, required this.child, required this.onTap});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(4),
    child: Material(
      color: const Color(0xFF1A1C20),
      borderRadius: BorderRadius.circular(6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: const BoxDecoration(
            border: Border(
              left: BorderSide(color: PL.yellow, width: 4),
              right: BorderSide(color: PL.yellow, width: 4),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              child,
              const SizedBox(height: 6),
              Text(
                'P$no',
                textAlign: TextAlign.center,
                style: PL.display(16, color: PL.yellow.withValues(alpha: .6)),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The shelves under the parking: parts, tools and supplies, running costs,
/// and the library.
class _Shelves extends StatelessWidget {
  final int cols;
  const _Shelves({required this.cols});
  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final shelves = [
      (Icons.settings_outlined, 'Parts', '${st.parts.length} spare parts', 1),
      (
        Icons.handyman_outlined,
        'Tools & supplies',
        '${st.shelf.length} items',
        0,
      ),
      (Icons.receipt_long, 'Running costs', 'rent, power, insurance', 2),
      (Icons.menu_book_outlined, 'Library', 'manuals and catalogues: soon', -1),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: LayoutBuilder(
        builder: (context, box) {
          final per = cols.clamp(2, 4);
          return Wrap(
            children: [
              for (final (icon, title, sub, tab) in shelves)
                SizedBox(
                  width: box.maxWidth / per,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Material(
                      color: PL.surface,
                      borderRadius: BorderRadius.circular(8),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: tab < 0
                            ? null
                            : () => openPage(
                                context,
                                WorkshopPage(initialTab: tab),
                              ),
                        child: Container(
                          decoration: const BoxDecoration(
                            border: Border(
                              bottom: BorderSide(color: PL.red, width: 4),
                            ),
                          ),
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(icon, color: tab < 0 ? PL.muted : null),
                              const SizedBox(height: 6),
                              Text(title, style: PL.heading(16)),
                              Text(
                                sub,
                                style: const TextStyle(
                                  color: PL.muted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
