// A. Garage home: the industrial workshop entrance, kept as it is, with
// less on it. The wall keeps the logo and three garage-wide stations; a
// search field and one Add button replace the counters; each bay shows the
// car large with a plaque that says, in words, how the car is.
import 'package:material_ui/material_ui.dart';

import '../brand.dart';
import '../logos.dart';
import '../screens/cars.dart' show GarageFloor, ParkingBay, WorkshopStation, GC;
import '../bay_picture.dart';
import '../theme.dart';
import 'demo_data.dart';
import 'frame.dart';
import 'quick_add.dart';
import 'ui.dart';

class GarageHome extends StatelessWidget {
  const GarageHome({super.key});

  @override
  Widget build(BuildContext context) => Frame(
    body: ColoredBox(
      color: GC.carbon,
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              const _Wall(),
              GarageFloor(
                children: [
                  for (final (i, v) in vehicles.indexed)
                    ParkingBay(
                      no: i + 1,
                      vehicle: BayPicture(v.car),
                      plaque: _Plaque(v),
                      onTap: () =>
                          Navigator.of(context).pushNamed('/car/${v.id}'),
                    ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Wall extends StatelessWidget {
  const _Wall();

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 700;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: GC.carbon,
        image: DecorationImage(
          image: AssetImage('assets/garage/garage_wall.jpg'),
          fit: BoxFit.cover,
          alignment: Alignment.topCenter,
        ),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                height: wide ? 120 : 88,
                child: const BrandLogo(),
              ),
            ),
          ),
          // Garage-level search and quick entry.
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => Navigator.of(context).pushNamed('/search'),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      height: 46,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xE6232529),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: PL.border),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.search, color: PL.muted, size: 20),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Search parts, notes, photos, documents…',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: PL.muted, fontSize: 14),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 46,
                  child: FilledButton.icon(
                    onPressed: () => showQuickAdd(context, null),
                    icon: const Icon(Icons.add),
                    label: const Text('Add'),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                WorkshopStation(
                  asset: 'shelf_parts',
                  icon: Icons.inventory_2_outlined,
                  label: 'Parts shelf',
                  counter: 'Spares & stock',
                  onTap: () => demoSnack(
                    context,
                    'Workshop shelf: unchanged from the current app.',
                  ),
                ),
                WorkshopStation(
                  asset: 'cabinet_tools',
                  icon: Icons.handyman_outlined,
                  label: 'Tools',
                  counter: 'Tools & consumables',
                  onTap: () => demoSnack(
                    context,
                    'Tools: unchanged from the current app.',
                  ),
                ),
                WorkshopStation(
                  asset: 'shelf_library',
                  icon: Icons.menu_book_outlined,
                  label: 'Library',
                  counter: 'Manuals & catalogues',
                  onTap: () => demoSnack(
                    context,
                    'Library: unchanged from the current app.',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The museum plate: who the car is, and how it is right now, in words.
class _Plaque extends StatelessWidget {
  final DVehicle v;
  const _Plaque(this.v);

  @override
  Widget build(BuildContext context) {
    final car = v.car;
    final brand = Logos.forCar(car.logo, car.make);
    final variant = [
      if (car.generation.isNotEmpty) car.generation,
      if (car.year != null) '${car.year}',
      if (car.color.isNotEmpty) car.color,
    ].join(' · ');
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF3A3D43),
            GC.graphite,
            Color(0xFF24262A),
            GC.graphite,
          ],
          stops: [0, .35, .7, 1],
        ),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: GC.silver.withValues(alpha: .28)),
        boxShadow: const [
          BoxShadow(
            color: Colors.black54,
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Container(
          decoration: const BoxDecoration(
            border: Border(left: BorderSide(color: GC.red, width: 4)),
          ),
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          child: Row(
            children: [
              if (brand != null) ...[
                LogoBadge(brand, size: 34),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      car.name,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: GC.text,
                      ),
                    ),
                    if (variant.isNotEmpty)
                      Text(
                        variant,
                        style: const TextStyle(fontSize: 12.5, color: GC.meta),
                      ),
                    const SizedBox(height: 6),
                    Text(
                      v.status,
                      style: const TextStyle(fontSize: 13, color: brass),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: GC.meta),
            ],
          ),
        ),
      ),
    );
  }
}
