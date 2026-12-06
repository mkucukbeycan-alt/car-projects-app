// Home: every car, grouped by where it is now.
import 'package:material_ui/material_ui.dart';

import '../calc.dart';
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

class GaragePage extends StatelessWidget {
  const GaragePage({super.key});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final m = st.money;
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
          : ListView(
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
                if (st.rates.isEmpty)
                  ListTile(
                    leading: const Icon(Icons.warning_amber, color: PL.yellow),
                    title: const Text('No exchange rates yet'),
                    subtitle: const Text(
                      'Import an Excel file or fetch TCMB rates to see USD totals.',
                    ),
                    onTap: () => openPage(context, const RatesPage()),
                  ),
                for (final s in CarStatus.values)
                  if (st.cars.any((c) => c.status == s)) ...[
                    SectionTitle(s.label),
                    for (final c in st.cars.where((c) => c.status == s))
                      _CarCard(
                        car: c,
                        totals: carTotals(
                          c,
                          st.costsOf(c.id),
                          st.budgetOf(c.id),
                          m,
                        ),
                      ),
                  ],
              ],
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

class _CarCard extends StatelessWidget {
  final Car car;
  final CarTotals totals;
  const _CarCard({required this.car, required this.totals});

  /// The photo with the brand logo on its corner; the logo alone if there
  /// is no photo yet.
  Widget _thumb() {
    final brand = Logos.forCar(
      car.logo,
      car.make.isEmpty ? car.name : car.make,
    );
    if (car.thumb.isEmpty && brand != null) {
      return Container(
        width: 72,
        height: 72,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFF4F5F7),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Image.asset(brand.asset, fit: BoxFit.contain),
      );
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        CarThumb(car.thumb),
        if (brand != null)
          Positioned(right: -6, bottom: -6, child: LogoBadge(brand, size: 28)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = totals;
    final c = car.currency;
    final purchase = t.of(t.byType[CostType.purchase]);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openPage(context, CarPage(carId: car.id)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _thumb(),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      car.title.isEmpty ? 'Unnamed car' : car.title,
                      style: PL.heading(22),
                    ),
                  ),
                  Pill(car.status.label, statusColor(car.status)),
                ],
              ),
              if (car.plate.isNotEmpty)
                Text(car.plate, style: const TextStyle(color: PL.muted)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 24,
                runSpacing: 10,
                children: [
                  Stat(cm(t.spent, c), 'Total spent', color: PL.text),
                  if (purchase > 0) Stat(cm(purchase, c), 'Purchase', size: 20),
                  Stat(
                    cm(t.of(t.byType[CostType.restoration]), c),
                    'Restoration & Upgrade',
                    size: 20,
                    color: typeColor(CostType.restoration),
                  ),
                  Stat(
                    cm(t.of(t.byType[CostType.maintenance]), c),
                    'Maintenance',
                    size: 20,
                    color: typeColor(CostType.maintenance),
                  ),
                  if (t.budgetLeft > 0)
                    Stat(
                      cm(t.budgetLeft, c),
                      'Budget left',
                      size: 20,
                      color: PL.yellow,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
