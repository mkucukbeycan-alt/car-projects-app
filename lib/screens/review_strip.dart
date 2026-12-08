// UX-01: the review lists of one car, reachable from its dossier. Counts
// and links only: every list is an existing page, nothing here changes a
// record, and the strip is hidden when there is nothing to review. The
// garage-wide tools stay in Settings > Data checks.
import 'package:material_ui/material_ui.dart';

import '../inventory.dart';
import '../models.dart';
import '../reconcile.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'inventory.dart' show UnlinkedPurchasesPage;
import 'maint_review.dart' show MaintReviewPage;
import 'reconcile.dart' show ReconcilePage;
import 'wish_review.dart' show DuplicateReviewPage;

/// The flags of [car] that are not zero.
List<(ReviewKind, String, int)> carReviewFlags(Store st, Car car) => [
  for (final f in reviewFlags(
    wishes: st.wishOf(car.id),
    maint: st.maintOf(car.id),
    budgets: st.budgetOf(car.id),
    unlinkedPurchases: unlinkedPurchases(
      {car.id: st.costsOf(car.id)},
      st.items,
      jobsByCar: {car.id: st.jobsOf(car.id)},
    ).length,
  ))
    if (f.$3 > 0) f,
];

/// The existing page of a list, opened for [car].
Widget reviewPageOf(ReviewKind k, Car car) => switch (k) {
  ReviewKind.readsDone || ReviewKind.oldTicks => MaintReviewPage(car: car),
  ReviewKind.pricedNoWork => ReconcilePage(carId: car.id),
  ReviewKind.duplicates => DuplicateReviewPage(carId: car.id),
  ReviewKind.purchases => UnlinkedPurchasesPage(carId: car.id),
};

class ReviewStrip extends StatelessWidget {
  final Car car;
  const ReviewStrip({super.key, required this.car});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final flags = carReviewFlags(st, car);
    if (flags.isEmpty) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 0, 12, 2),
              child: Text(
                'TO REVIEW ON THIS CAR',
                style: TextStyle(
                  color: PL.yellow,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 0, 12, 4),
              child: Text(
                'Review flags, not confirmed problems. Nothing changes until '
                'you choose, one record at a time.',
                style: TextStyle(color: PL.muted, fontSize: 12),
              ),
            ),
            for (final (k, label, n) in flags)
              ListTile(
                key: ValueKey('review-${k.name}'),
                dense: true,
                visualDensity: VisualDensity.compact,
                title: Text(label),
                leading: CircleAvatar(
                  radius: 14,
                  backgroundColor: PL.surface,
                  child: Text(
                    '$n',
                    style: const TextStyle(fontSize: 12, color: PL.yellow),
                  ),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openPage(context, reviewPageOf(k, car)),
              ),
          ],
        ),
      ),
    );
  }
}
